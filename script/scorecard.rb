#!/usr/bin/env ruby
# Copyright (c) 2026 Vitalii Lazebnyi
# typed: strict
# frozen_string_literal: true

# Fails when a dependency's OpenSSF Scorecard is below THRESHOLD, or when the dependency has no score at all (it
# names no GitHub repository, or Scorecard has not scored that repository), unless script/scorecard_allowlist.yml
# allows that dependency with a reason. It scores every gem of Gemfile.lock and every GitHub Action the workflows
# use, through the source repository each one names.
#
# The Scorecard API changes without any commit here, and it does not answer the same for every repository every
# time (a repository it has a result for can come back as "not found"). So that the same commit gets the same
# verdict, the allowlist records what was reviewed, and the two answers are told apart:
# - "no result" for a dependency with an allowance is that allowance's business, whatever it was reviewed at;
# - "no result" for a dependency without one is asked again (Index::ATTEMPTS times) before it fails as NOT SCORED;
# - a score below the threshold fails unless the allowance was reviewed at a score below the threshold;
# - an allowance that is not needed now (the dependency scores at or above the threshold) is only reported, and
#   fails in the strict run (UPSTREAM_STRICT=true: the weekly and the manually started Security workflow), which
#   is where the list is cleaned up.
# A request that fails otherwise (the network, a server error) is repeated as well, and then fails the check.
#
# actions/dependency-review-action can only warn on a single, global level for the dependencies a pull
# request adds; this check covers the whole bundle and allows exceptions one package at a time.

require 'date'
require 'json'
require 'net/http'
require 'openssl'
require 'sorbet-runtime'
require 'yaml'

# The dependency Scorecard check behind `rake scorecard`.
module Scorecard
  # The level below which a dependency needs an allowance (the default of actions/dependency-review-action).
  THRESHOLD = 3.0
  # The project directory.
  ROOT = T.let(File.expand_path('..', __dir__), String)
  # The allowances: kind => name => { "reviewed_score", "reviewed_on", "reason" }.
  ALLOWLIST = T.let(
    YAML.safe_load_file(File.join(ROOT, 'script', 'scorecard_allowlist.yml'), permitted_classes: [Date]),
    T::Hash[String, T::Hash[String, T::Hash[String, Object]]]
  )
  # Whether an allowance that is not needed now fails the check (the scheduled run) or is only reported.
  STRICT = T.let(ENV.fetch('UPSTREAM_STRICT', 'false') == 'true', T::Boolean)
  public_constant :THRESHOLD, :ROOT, :ALLOWLIST, :STRICT

  # A request to rubygems.org or the Scorecard API did not succeed.
  class RequestFailed < StandardError; end

  # One dependency: its kind (gems or actions), its name and its GitHub repository (when it names one).
  class Dependency
    extend T::Sig

    # @param key [Array(String, String)] the kind (gems or actions) and the name
    # @param repository [String, nil] owner/name on GitHub
    sig { params(key: T::Array[String], repository: T.nilable(String)).void }
    def initialize(key, repository)
      @key = key
      @repository = repository
      # Without an allowance, "no result" fails the check, so it has to be the answer every time.
      attempts = allowance ? 1 : Index::ATTEMPTS
      @score = T.let(repository&.then { |name| Index.score(name, attempts) }, T.nilable(Float))
    end

    # @return [Array(String, String)] the kind (gems or actions) and the name
    sig { returns(T::Array[String]) }
    attr_reader :key

    # @return [String, nil] owner/name on GitHub
    sig { returns(T.nilable(String)) }
    attr_reader :repository

    # @return [String] the kind and the name
    sig { returns(String) }
    def label
      key.join(' ')
    end

    # @return [String] the kind, the name, the repository and the score
    sig { returns(String) }
    def describe
      "#{label} (#{repository || 'no GitHub repository'}): #{score || 'not scored'}"
    end

    # @return [Hash{String => Object}, nil] the allowance of this dependency
    sig { returns(T.nilable(T::Hash[String, Object])) }
    def allowance
      ALLOWLIST.fetch(key.first.to_s, {})[key.last.to_s]
    end

    # @return [Float, nil] the Scorecard score of its repository, or nil when it has none
    sig { returns(T.nilable(Float)) }
    attr_reader :score

    # @return [Boolean] whether the score reaches the threshold; a dependency without a score does not
    sig { returns(T::Boolean) }
    def passing?
      (score || 0.0) >= THRESHOLD
    end

    # @return [String] what is wrong with the score of a dependency that is not passing
    sig { returns(String) }
    def verdict
      score ? "BELOW #{THRESHOLD}" : 'NOT SCORED'
    end

    # Whether the allowlist allows the dependency as it is now. Without a score now, any allowance stands (the
    # API has no result, or did not give it this time). With a score below the threshold, only an allowance that
    # was reviewed at a score below the threshold does, so a repository that Scorecard starts to score low, or
    # that drops below the threshold, is reviewed again.
    #
    # @return [Boolean]
    sig { returns(T::Boolean) }
    def allowed?
      return false unless allowance

      !score || reviewed_low?
    end

    # @return [Boolean] whether the dependency has an allowance that it does not need now
    sig { returns(T::Boolean) }
    def needless_allowance?
      passing? && allowance ? !reviewed_passing? : false
    end

    private

    # @return [Float, nil] the score the allowance was reviewed at, if it was reviewed at one
    sig { returns(T.nilable(Float)) }
    def reviewed_score
      allowance&.fetch('reviewed_score')&.then { |reviewed| Float(reviewed.to_s) }
    end

    # @return [Boolean] whether the allowance was reviewed at a score below the threshold
    sig { returns(T::Boolean) }
    def reviewed_low?
      (reviewed_score || THRESHOLD) < THRESHOLD
    end

    # @return [Boolean] whether the allowance records a score that reaches the threshold: the dependency passes,
    #   and the allowance only stands in when the API does not give that score
    sig { returns(T::Boolean) }
    def reviewed_passing?
      (reviewed_score || 0.0) >= THRESHOLD
    end
  end

  # rubygems.org and the Scorecard API.
  module Index
    # The owner/name part of a GitHub repository URL.
    GITHUB_REPOSITORY = %r{\Ahttps?://github\.com/([\w.-]+/[\w.-]+?)(?:\.git)?(?:/.*)?\z}
    # What a request that got no answer raises: the network, or TLS.
    NO_ANSWER = T.let(
      [SystemCallError, SocketError, Timeout::Error, OpenSSL::SSL::SSLError, EOFError].freeze,
      T::Array[T.class_of(StandardError)]
    )
    # How many times a request is made before its failure, or "no result" where a result is needed, is final.
    ATTEMPTS = 4
    # The seconds to wait after the first failed attempt; every later attempt waits that much longer.
    PAUSE = 2.0
    public_constant :GITHUB_REPOSITORY, :NO_ANSWER, :ATTEMPTS, :PAUSE

    class << self
      extend T::Sig

      # The parsed JSON of a GET request, or nil when there is nothing at +url+. A request that fails (no answer,
      # or any status but "found" and "not found") is repeated.
      #
      # @param url [String]
      # @return [Hash{String => Object}, nil]
      # @raise [RequestFailed] when every attempt failed
      sig { params(url: String).returns(T.nilable(T::Hash[String, Object])) }
      def get_json(url)
        response = patiently(ATTEMPTS) { answer(url) } or raise(RequestFailed, "GET #{url} failed #{ATTEMPTS} times")
        JSON.parse(response.body.to_s) unless response.is_a?(Net::HTTPNotFound)
      end

      # The GitHub repository a gem names as its source, or nil.
      #
      # @param name [String]
      # @return [String, nil]
      sig { params(name: String).returns(T.nilable(String)) }
      def gem_repository(name)
        metadata = get_json("https://rubygems.org/api/v1/gems/#{name}.json") || {}
        urls = metadata.values_at('source_code_uri', 'homepage_uri')
        urls.filter_map { |url| url.to_s[GITHUB_REPOSITORY, 1] }
          .first
      end

      # The Scorecard score of a GitHub repository, or nil when Scorecard has no result for it. The API sometimes
      # has no result for a repository it has scored, so where "no result" decides the check it is asked again.
      #
      # @param repository [String] owner/name
      # @param attempts [Integer] how many times the API is asked while it has no result
      # @return [Float, nil]
      sig { params(repository: String, attempts: Integer).returns(T.nilable(Float)) }
      def score(repository, attempts)
        url = "https://api.securityscorecards.dev/projects/github.com/#{repository}"
        result = patiently(attempts) { get_json(url) }
        Float(result.fetch('score').to_s) if result
      end

      private

      # What the block returns, called again after a growing pause while it returns nil, +attempts+ times at most.
      sig do
        type_parameters(:Result)
          .params(attempts: Integer, _block: T.proc.returns(T.nilable(T.type_parameter(:Result))))
          .returns(T.nilable(T.type_parameter(:Result)))
      end
      def patiently(attempts, &_block)
        1.upto(attempts - 1) do |number|
          result = yield
          return result if result

          sleep(number * PAUSE)
        end
        yield
      end

      # The response to a GET request when it is an answer (found or not found); nil, after printing why, when
      # the request failed or the server refused it.
      sig { params(url: String).returns(T.nilable(Net::HTTPResponse)) }
      def answer(url)
        response = Net::HTTP.get_response(URI(url))
        return response if response.is_a?(Net::HTTPSuccess) || response.is_a?(Net::HTTPNotFound)

        puts("GET #{url}: #{response.code}")
      rescue *NO_ANSWER
        puts("GET #{url}: no answer")
      end
    end
  end

  # The dependencies of the project.
  module Dependencies
    class << self
      extend T::Sig

      # Every gem of Gemfile.lock and every GitHub Action of the workflows.
      #
      # @return [Array<Dependency>]
      sig { returns(T::Array[Dependency]) }
      def all
        gems + actions
      end

      private

      sig { returns(T::Array[Dependency]) }
      def gems
        names = matches(File.read(File.join(ROOT, 'Gemfile.lock'))[/^GEM\n.*?\n\n/m].to_s, /^    ([\w.-]+) \(/)
        names.map { |name| Dependency.new(['gems', name], Index.gem_repository(name)) }
      end

      sig { returns(T::Array[Dependency]) }
      def actions
        workflows = Dir.glob(File.join(ROOT, '.github', 'workflows', '*.yml')).map { |path| File.read(path) }
        repositories = matches(workflows.join("\n"), %r{uses: ([\w.-]+/[\w.-]+)(?:/[\w./-]+)?@})
        repositories.map { |name| Dependency.new(['actions', name], name) }
      end

      # The first group of every match of +pattern+ in +text+, without repetitions.
      sig { params(text: String, pattern: Regexp).returns(T::Array[String]) }
      def matches(text, pattern)
        found = text.scan(pattern).map { |(group)| group.to_s }
        found.uniq!
        found
      end
    end
  end

  class << self
    extend T::Sig

    # Score every dependency and print the result.
    #
    # @return [Integer] the exit status: 0 when every dependency passes
    sig { returns(Integer) }
    def run
      problems = self.problems
      problems.each { |problem| warn(problem) }
      problems.size.clamp(0, 1)
    end

    # Every dependency below the threshold or without a score, and every stale allowance.
    #
    # @return [Array<String>]
    sig { returns(T::Array[String]) }
    def problems
      dependencies = Dependencies.all
      dependencies.filter_map { |dependency| problem(dependency) } + stale(dependencies)
    end

    # The problem with +dependency+, or nil; prints its score.
    #
    # @param dependency [Dependency]
    # @return [String, nil]
    sig { params(dependency: Dependency).returns(T.nilable(String)) }
    def problem(dependency)
      label = dependency.describe
      return low(dependency, label) unless dependency.passing?

      puts(label)
      needless(dependency) if dependency.needless_allowance?
    end

    # An allowance for a package that is no longer a dependency.
    #
    # @param dependencies [Array<Dependency>]
    # @return [Array<String>]
    sig { params(dependencies: T::Array[Dependency]).returns(T::Array[String]) }
    def stale(dependencies)
      listed = ALLOWLIST.flat_map { |kind, entries| [kind].product(entries.keys) }
      (listed - dependencies.map(&:key)).map { |key| "STALE ALLOWANCE (no longer a dependency): #{key.join(' ')}" }
    end

    private

    # The allowance of a dependency that reaches the threshold now: a problem in the strict run, where the list
    # is cleaned up, and only reported otherwise, since no commit made it needless.
    sig { params(dependency: Dependency).returns(T.nilable(String)) }
    def needless(dependency)
      message = "STALE ALLOWANCE (scores #{dependency.score} now): #{dependency.label}"
      return message if STRICT

      puts("not needed now, and kept until the strict run: #{message}")
    end

    # A dependency below the threshold or without a score: allowed (printed with its reason) or a problem.
    sig { params(dependency: Dependency, label: String).returns(T.nilable(String)) }
    def low(dependency, label)
      return "#{dependency.verdict}: #{label}" unless dependency.allowed?

      puts("allowed: #{label} - #{dependency.allowance&.fetch('reason')}")
    end
  end
end

exit(Scorecard.run)
