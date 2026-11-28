#!/usr/bin/env ruby
# Copyright (c) 2026 Vitalii Lazebnyi
# typed: strict
# frozen_string_literal: true

require 'json'
require 'net/http'
require 'open3'
require 'sorbet-runtime'
require 'time'
require 'yaml'

# Fails when anything in the toolchain is not at its newest release and is not on the documented hold list
# (script/outdated_holds.yml), or when a listed hold is no longer needed:
# - every gem of the bundle (`bundle outdated`),
# - RubyGems and Bundler,
# - the Ruby in .ruby-version, and every Ruby the workflows name (each must be the newest patch of its minor),
# - every GitHub Action, pinned to the commit of its newest release tag,
# - every release binary of tools/releases.txt,
# - the Python of the linters (.python-version): the newest minor release, unless a documented hold names another.
#
# The newest releases change without any commit here. On pushes and pull requests the check therefore honors the
# cooldown that .github/dependabot.yml gives every update: something is outdated only once a release that it is
# behind has been public for that many days, and until then the newer release is reported (COOLDOWN) without
# failing. So an unrelated change is never asked for an update that Dependabot is told to hold back, and the
# repository still cannot fall behind for longer than the cooldown. The strict run (UPSTREAM_STRICT=true: the
# weekly and the manually started workflow, .github/workflows/outdated.yml) has no cooldown.
#
# The release dates come from rubygems.org, PyPI and the GitHub API (GH_TOKEN, when set, authenticates the
# requests to the latter).
module Outdated
  extend T::Sig

  ROOT = T.let(File.expand_path('..', __dir__), String)
  # Whether a newer release counts from the moment it is public (the scheduled run), not after the cooldown.
  STRICT = T.let(ENV.fetch('UPSTREAM_STRICT', 'false') == 'true', T::Boolean)
  public_constant :ROOT, :STRICT

  # The GitHub API, for the dates of releases.
  module GitHub
    extend T::Sig

    # @param path [String] the path of a resource of the API
    # @return [String, nil] the resource (JSON), or nil when there is none
    sig { params(path: String).returns(T.nilable(String)) }
    def self.get(path)
      uri = URI("https://api.github.com/#{path}")
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |http| http.request(request(uri)) }
      return response.body.to_s if response.is_a?(Net::HTTPSuccess)

      abort("GET #{uri}: #{response.code}") unless response.is_a?(Net::HTTPNotFound)
    end

    # @param uri [URI::Generic]
    # @return [Net::HTTP::Get] the request for +uri+, authenticated when the environment has a token
    sig { params(uri: URI::Generic).returns(Net::HTTP::Get) }
    def self.request(uri)
      token = ENV.fetch('GH_TOKEN', '')
      Net::HTTP::Get.new(uri, token.empty? ? {} : { Authorization: "Bearer #{token}" })
    end

    # @param repository [String] +owner/name+
    # @return [Array<String>] the names of the status checks that the rules of its main branch require
    sig { params(repository: String).returns(T::Array[String]) }
    def self.required_checks(repository)
      rules = get("repos/#{repository}/rules/branches/main") or abort("#{repository} has no rules for main")
      checks = JSON.parse(rules).flat_map { |rule| rule.dig('parameters', 'required_status_checks').to_a }
      checks.map { |check| check.fetch('context').to_s }
    end

    # When a release tag was published: the publication of its GitHub release, or, for a tag without one, the
    # date of the commit it points to.
    #
    # @param repository [String] +owner/name+
    # @param tag [String]
    # @param commit [String] the commit of the tag
    # @return [Time]
    sig { params(repository: String, tag: String, commit: String).returns(Time) }
    def self.released(repository, tag, commit)
      release = get("repos/#{repository}/releases/tags/#{tag}")
      date = release ? JSON.parse(release).fetch('published_at') : commit_date(repository, commit)
      Time.iso8601(date.to_s)
    end

    # @param repository [String] +owner/name+
    # @param commit [String]
    # @return [String] the date of the commit
    sig { params(repository: String, commit: String).returns(String) }
    def self.commit_date(repository, commit)
      found = get("repos/#{repository}/commits/#{commit}") or abort("#{repository} has no commit #{commit}")
      JSON.parse(found).dig('commit', 'committer', 'date').to_s
    end
  end

  # Newest releases, as published upstream.
  module Upstream
    extend T::Sig

    # Release tags of the form `1.2.3` or `v1.2.3` (`v1_2_3` for the Rubies before 4.0), optionally peeled (`^{}`).
    RELEASE_TAG = %r{\Arefs/tags/(v?\d+[._]\d+[._]\d+)(\^\{\})?\z}
    public_constant :RELEASE_TAG

    # @param text [String] a version, with or without a leading +v+
    # @return [Gem::Version]
    sig { params(text: String).returns(Gem::Version) }
    def self.version(text)
      Gem::Version.new(text.delete_prefix('v').tr('_', '.'))
    end

    # @param name [String] a gem name
    # @return [String] the newest release of the gem on rubygems.org
    sig { params(name: String).returns(String) }
    def self.gem(name)
      body = Net::HTTP.get(URI("https://rubygems.org/api/v1/versions/#{name}/latest.json")).to_s
      JSON.parse(body).fetch('version').to_s
    end

    # When the oldest release of a gem that is newer than +version+ was published.
    #
    # @param name [String] a gem name
    # @param version [String] a release of the gem
    # @return [Time, nil] nil when no release is newer
    sig { params(name: String, version: String).returns(T.nilable(Time)) }
    def self.gem_released_after(name, version)
      body = Net::HTTP.get(URI("https://rubygems.org/api/v1/versions/#{name}.json")).to_s
      releases = JSON.parse(body).reject { |release| release.fetch('prerelease') }
      oldest_after(releases.to_h { |release| release.fetch_values('number', 'created_at') }, version)
    end

    # @param name [String] a Python package name
    # @return [String] the newest release of the package on PyPI
    sig { params(name: String).returns(String) }
    def self.pypi(name)
      body = Net::HTTP.get(URI("https://pypi.org/pypi/#{name}/json")).to_s
      JSON.parse(body).fetch('info').fetch('version').to_s
    end

    # When the oldest release of a Python package that is newer than +version+ was published.
    #
    # @param name [String] a Python package name
    # @param version [String] a release of the package
    # @return [Time, nil] nil when no release is newer
    sig { params(name: String, version: String).returns(T.nilable(Time)) }
    def self.pypi_released_after(name, version)
      body = Net::HTTP.get(URI("https://pypi.org/pypi/#{name}/json")).to_s
      uploads = JSON.parse(body).fetch('releases').transform_values { |files| files.dig(0, 'upload_time_iso_8601') }
      oldest_after(uploads.compact.select { |number, _| Gem::Version.correct?(number) }, version)
    end

    # @param dates [Hash{String => String}] the publication date of every release, by version
    # @param version [String] a release
    # @return [Time, nil] when the oldest release that is newer than +version+ was published; nil when none is
    sig { params(dates: T::Hash[String, String], version: String).returns(T.nilable(Time)) }
    def self.oldest_after(dates, version)
      floor = version(version)
      newer = dates.select { |number, _| version(number) > floor }
      newer.values.map { |date| Time.iso8601(date) }
        .min
    end

    # @param name [String] a gem name
    # @param version [String] a release of the gem
    # @return [Proc] gives the time the oldest release of the gem that is newer than +version+ was published
    sig { params(name: String, version: String).returns(T.proc.returns(T.nilable(Time))) }
    def self.gem_age(name, version)
      -> { gem_released_after(name, version) }
    end

    # @param repository [String] +owner/name+
    # @param tag [String] a release tag of the repository
    # @return [Proc] gives the time the oldest release tag that is newer than +tag+ was published
    sig { params(repository: String, tag: String).returns(T.proc.returns(T.nilable(Time))) }
    def self.tag_age(repository, tag)
      floor = version(tag)
      -> { tag_released(repository) { |release| release > floor } }
    end

    # When the oldest of the release tags of a GitHub repository that the block selects was published.
    #
    # @param repository [String] +owner/name+
    # @yieldparam release [Gem::Version] the version of a release tag
    # @yieldreturn [Boolean] whether the release counts
    # @return [Time, nil] nil when the block selects none
    sig do
      params(repository: String, _block: T.proc.params(release: Gem::Version).returns(T::Boolean))
        .returns(T.nilable(Time))
    end
    def self.tag_released(repository, &_block)
      selected = tags(repository).select { |tag, _| yield(version(tag)) }
      selected.map { |tag, commit| Outdated::GitHub.released(repository, tag, commit) }
        .min
    end

    # @return [Array<Gem::Version>] every Ruby release
    sig { returns(T::Array[Gem::Version]) }
    def self.rubies
      index = Net::HTTP.get(URI('https://cache.ruby-lang.org/pub/ruby/index.txt')).to_s
      index.scan(/^ruby-(\d+\.\d+\.\d+)\t/).map { |(release)| version(release.to_s) }
    end

    # The newest release tag of a GitHub repository and the commit it points to: an annotated tag lists its
    # commit under `tag^{}` (after the tag object, so it wins), a lightweight tag only under `tag`.
    #
    # @param repository [String] +owner/name+
    # @return [Array(String, String)] the tag and its commit
    sig { params(repository: String).returns([String, String]) }
    def self.tag(repository)
      tags = tags(repository)
      newest = tags.keys.max_by { |tag| version(tag) }
        .to_s
      [newest, tags.fetch(newest)]
    end

    # @param repository [String] +owner/name+
    # @return [Hash{String => String}] the commit of every release tag of a GitHub repository
    sig { params(repository: String).returns(T::Hash[String, String]) }
    def self.tags(repository)
      refs, status = Open3.capture2('git', 'ls-remote', '--tags', "https://github.com/#{repository}")
      abort("git ls-remote #{repository} failed") unless status.success?
      refs.lines.filter_map { |line| tag_entry(line) }
        .to_h
    end

    # @param line [String] a line of `git ls-remote --tags`
    # @return [Array(String, String), nil] the release tag and its commit, nil for any other ref
    sig { params(line: String).returns(T.nilable([String, String])) }
    def self.tag_entry(line)
      commit, ref = line.split
      match = Outdated::Upstream::RELEASE_TAG.match(ref.to_s)
      [match.captures.first.to_s, commit.to_s] if match
    end
  end

  # Collects every problem, so that one run reports all of them.
  class Report
    extend T::Sig

    # The seconds of a day.
    DAY = 86_400
    private_constant :DAY

    # The days a newer release may be public before what is behind it counts as outdated: the cooldown of
    # .github/dependabot.yml, which is the same for every ecosystem, and none in the strict run.
    #
    # @return [Integer]
    sig { returns(Integer) }
    def self.cooldown
      return 0 if Outdated::STRICT

      days = File.read(File.join(Outdated::ROOT, '.github', 'dependabot.yml')).scan(/^ *default-days: *(\d+) *$/)
      days.uniq!
      abort('.github/dependabot.yml must set the same cooldown default-days for every ecosystem') unless days.one?
      Integer(days.join)
    end

    # @param cooldown [Integer] the days a newer release may be public before what is behind it is a problem
    sig { params(cooldown: Integer).void }
    def initialize(cooldown)
      @problems = T.let([], T::Array[String])
      @cooldown = cooldown
    end

    # Prints what was checked.
    #
    # @param message [String]
    # @return [void]
    sig { params(message: String).void }
    def checked(message)
      puts(message)
    end

    # Records a problem.
    #
    # @param message [String]
    # @return [void]
    sig { params(message: String).void }
    def problem(message)
      @problems << message
    end

    # Prints a comparison with the newest release, and records a problem unless +current+ is +newest+, or every
    # release that +current+ is behind is still in its cooldown.
    #
    # @param subject [String] what is compared
    # @param current [String] its version
    # @param newest [String] the newest release
    # @yieldreturn [Time, nil] when the oldest release that +current+ is behind was published, if that is known
    # @return [void]
    sig do
      params(subject: String, current: String, newest: String, released: T.nilable(T.proc.returns(T.nilable(Time))))
        .void
    end
    def compare(subject, current, newest, &released)
      checked("#{subject}: #{current} (newest #{newest})")
      return if current == newest

      behind("#{subject} #{current} -> #{newest}", released)
    end

    # Compares a release of a gem with the newest one on rubygems.org.
    #
    # @param subject [String] what is compared
    # @param name [String] the gem
    # @param version [String] its release
    # @return [void]
    sig { params(subject: String, name: String, version: String).void }
    def compare_gem(subject, name, version)
      compare(subject, version, Outdated::Upstream.gem(name), &Outdated::Upstream.gem_age(name, version))
    end

    # Records what is behind a newer release as a problem, unless that release is still in its cooldown.
    #
    # @param change [String] what is behind, and the release it is behind
    # @param released [Proc, nil] gives the time the oldest newer release was published, if that is known
    # @return [void]
    sig { params(change: String, released: T.nilable(T.proc.returns(T.nilable(Time)))).void }
    def behind(change, released)
      return problem("OUTDATED: #{change}") unless @cooldown.positive? && cooling?(released&.call)

      checked("COOLDOWN (public for less than #{@cooldown} days): #{change}")
    end

    # Prints every problem.
    #
    # @return [Boolean] whether there is none
    sig { returns(T::Boolean) }
    def passed?
      @problems.each { |message| warn(message) }
      @problems.empty?
    end

    private

    # @param released [Time, nil] when a release was published, if that is known
    # @return [Boolean] whether the release is known to be younger than the cooldown
    sig { params(released: T.nilable(Time)).returns(T::Boolean) }
    def cooling?(released)
      released ? Time.now - released < @cooldown * DAY : false
    end
  end

  # The outdated gems of the bundle, as `bundle outdated --parseable` lists them.
  module Bundle
    extend T::Sig

    # One line of `bundle outdated --parseable`.
    OUTDATED_LINE = /\A(\S+) \(newest ([^,\s]+), installed ([^,)\s]+)/
    # `bundle outdated` refuses to run in deployment mode, which the bundler cache of `ruby/setup-ruby` turns on.
    ENVIRONMENT = T.let({ BUNDLE_DEPLOYMENT: 'false', BUNDLE_FROZEN: 'false' }.freeze, T::Hash[Symbol, String])
    public_constant :OUTDATED_LINE, :ENVIRONMENT

    # @return [Array<Array(String, String, String)>] name, newest and installed version of every outdated gem
    sig { returns(T::Array[[String, String, String]]) }
    def self.outdated
      environment = Outdated::Bundle::ENVIRONMENT.transform_keys(&:to_s)
      output, status = Open3.capture2e(environment, 'bundle', 'outdated', '--parseable', chdir: Outdated::ROOT)
      # `bundle outdated` exits 1 when it reports an outdated gem, and with any other status when it could not check.
      abort("bundle outdated failed:\n#{output}") unless [0, 1].include?(status.exitstatus)
      output.lines.filter_map { |line| entry(line) }
    end

    # @param line [String] a line of `bundle outdated --parseable`
    # @return [Array(String, String, String), nil] name, newest and installed version, nil for any other line
    sig { params(line: String).returns(T.nilable([String, String, String])) }
    def self.entry(line)
      match = Outdated::Bundle::OUTDATED_LINE.match(line) or return
      name, newest, installed = match.captures
      [name.to_s, newest.to_s, installed.to_s]
    end
  end

  # The gems of the bundle, RubyGems and Bundler, against the gem holds.
  class Gems
    extend T::Sig

    # @param holds [Hash{String => Hash}] the gem holds
    # @param report [Report]
    sig { params(holds: T::Hash[String, T::Hash[String, Object]], report: Outdated::Report).void }
    def initialize(holds, report)
      @holds = holds
      @report = report
    end

    # Runs the checks.
    #
    # @return [void]
    sig { void }
    def check
      check_bundle
      [['rubygems-update', Gem::VERSION], ['bundler', Bundler::VERSION]].each do |name, installed|
        @report.compare_gem(name, name, installed)
      end
    end

    private

    # Every outdated gem of the bundle is held at its newest release, and every gem hold is still needed.
    #
    # @return [void]
    sig { void }
    def check_bundle
      outdated = Outdated::Bundle.outdated
      outdated.each { |name, newest, installed| check_gem(name, newest, installed) }
      (@holds.keys - outdated.map(&:first)).each { |name| @report.problem("STALE HOLD (no longer outdated): #{name}") }
    end

    # @param name [String] an outdated gem
    # @param newest [String] its newest release
    # @param installed [String] the installed release
    # @return [void]
    sig { params(name: String, newest: String, installed: String).void }
    def check_gem(name, newest, installed)
      held = @holds.dig(name, 'newest')&.to_s
      age = Outdated::Upstream.gem_age(name, held || installed)
      @report.compare("gem #{name} (installed #{installed}), held at", held.to_s, newest, &age)
    end
  end

  # The Rubies of .ruby-version and of the workflows, against the Ruby holds.
  class Rubies
    extend T::Sig

    # @param holds [Hash{String => Hash}] the Ruby holds, by job
    # @param workflows [Hash{String => String}] the text of every workflow, by file name
    # @param report [Report]
    sig do
      params(
        holds: T::Hash[String, T::Hash[String, Object]],
        workflows: T::Hash[String, String],
        report: Outdated::Report
      ).void
    end
    def initialize(holds, workflows, report)
      @holds = holds
      @workflows = workflows
      @report = report
      @releases = T.let(Outdated::Upstream.rubies, T::Array[Gem::Version])
    end

    # Runs the checks.
    #
    # @return [void]
    sig { void }
    def check
      check_current
      @workflows.each { |name, text| check_workflow(name, text) }
      @holds.each { |job, hold| check_hold(job, hold) }
    end

    private

    # The Ruby in .ruby-version is the newest release.
    #
    # @return [void]
    sig { void }
    def check_current
      current = File.read(File.join(Outdated::ROOT, '.ruby-version')).strip
      age = Outdated::Upstream.tag_age('ruby/ruby', current)
      @report.compare('Ruby in .ruby-version', current, @releases.max.to_s, &age)
    end

    # Every Ruby a workflow names is the newest release of its series.
    #
    # @param name [String] the workflow file
    # @param text [String] its text
    # @return [void]
    sig { params(name: String, text: String).void }
    def check_workflow(name, text)
      rubies = text.scan(/^ *(?:- |ruby-version: )(\d+\.\d+\.\d+)$/).flatten - required_rubies(name)
      rubies.uniq.each { |ruby| check_series(name, Outdated::Upstream.version(ruby.to_s)) }
    end

    # The Rubies of a workflow that stay as they are while a required status check is named after them.
    #
    # @param name [String] the workflow file
    # @return [Array<String>]
    sig { params(name: String).returns(T::Array[String]) }
    def required_rubies(name)
      @holds.values.filter_map do |hold|
        repository, workflow, version = hold.values_at('required_by', 'workflow', 'version')
        version.to_s if repository && workflow.to_s.end_with?(name)
      end
    end

    # A Ruby that a workflow names is the newest release of its series.
    #
    # @param name [String] the workflow file
    # @param ruby [Gem::Version] a Ruby it names
    # @return [void]
    sig { params(name: String, ruby: Gem::Version).void }
    def check_series(name, ruby)
      following = ruby.bump
      @report.compare("Ruby of its series in #{name}", ruby.to_s, newest_of_series(ruby).to_s) do
        Outdated::Upstream.tag_released('ruby/ruby') { |release| release > ruby && release < following }
      end
    end

    # @param version [Gem::Version] a Ruby release
    # @return [Gem::Version, nil] the newest release of its series
    sig { params(version: Gem::Version).returns(T.nilable(Gem::Version)) }
    def newest_of_series(version)
      series = version.segments.first(2)
      @releases.select { |release| release.segments.first(2) == series }
        .max
    end

    # A job that runs on another Ruby than .ruby-version still does, as its hold says, and a hold for a required
    # status check is still needed.
    #
    # @param job [String]
    # @param hold [Hash]
    # @return [void]
    sig { params(job: String, hold: T::Hash[String, Object]).void }
    def check_hold(job, hold)
      workflow, version = hold.fetch_values('workflow', 'version').map(&:to_s)
      @report.checked("Ruby hold #{job}: #{version} (#{workflow})")
      pinned = @workflows.fetch(File.basename(workflow.to_s), '').match?(/(?:ruby-version:|-) #{version}\n/)
      @report.problem("RUBY HOLD #{job}: #{workflow} does not run Ruby #{version}") unless pinned
      check_requirement(job, hold['required_by'])
    end

    # A hold for a job whose name a ruleset requires as a status check is needed while the ruleset does.
    #
    # @param job [String] the name of the job, which is the name of the status check
    # @param repository [Object] the repository (+owner/name+) whose ruleset requires it, nil for any other hold
    # @return [void]
    sig { params(job: String, repository: T.nilable(Object)).void }
    def check_requirement(job, repository)
      return unless repository
      return if Outdated::GitHub.required_checks(repository.to_s).include?(job)

      @report.problem("STALE HOLD (#{repository} no longer requires the check): #{job}")
    end
  end

  # A release tag of a GitHub repository that something is pinned to, with or without the commit of the tag.
  class Pin
    extend T::Sig

    # @param repository [String] +owner/name+
    # @param tag [String] the release tag that is pinned
    # @param commit [String, nil] the commit that is pinned, when the pin names one
    sig { params(repository: String, tag: String, commit: T.nilable(String)).void }
    def initialize(repository, tag, commit = nil)
      @repository = repository
      @tag = tag
      @pinned = T.let([tag, commit].compact, T::Array[String])
    end

    # The pin is the newest release tag of its repository (and the commit of that tag, when it names one).
    #
    # @param subject [String] what is pinned
    # @param report [Report]
    # @return [void]
    sig { params(subject: String, report: Outdated::Report).void }
    def check(subject, report)
      newest = Outdated::Upstream.tag(@repository).first(@pinned.size)
      report.compare(subject, @pinned.join(' '), newest.join(' '), &Outdated::Upstream.tag_age(@repository, @tag))
    end
  end

  # The GitHub Actions and the downloaded tools of the workflows.
  class Workflows
    extend T::Sig

    # `uses: owner/repo[/path]@<sha>  # <tag>`
    ACTION = %r{uses: ([\w.-]+/[\w.-]+)[\w./-]*@(\h{40}) +# (\S+)}
    public_constant :ACTION

    # @param text [String] the text of a workflow
    # @param pattern [Regexp] a pin, with a group for each of its parts
    # @return [Array<Array<String>>] the parts of every distinct pin in +text+
    sig { params(text: String, pattern: Regexp).returns(T::Array[T::Array[String]]) }
    def self.pins(text, pattern)
      Set.new(text.scan(pattern)) { |pin| Kernel.Array(pin).map(&:to_s) }
        .to_a
    end

    # @param report [Report]
    sig { params(report: Outdated::Report).void }
    def initialize(report)
      @report = report
    end

    # Every action of a workflow is pinned to the commit of its newest release tag.
    #
    # @param name [String] the workflow file
    # @param text [String] its text
    # @return [void]
    sig { params(name: String, text: String).void }
    def check(name, text)
      Outdated::Workflows.pins(text, Outdated::Workflows::ACTION).each { |pin| action(name, pin) }
    end

    private

    # @param name [String] the workflow file
    # @param pin [Array(String, String, String)] the action's repository, the commit it is pinned to and the
    #   release tag the pin names
    # @return [void]
    sig { params(name: String, pin: T::Array[String]).void }
    def action(name, pin)
      repository, commit, tag = pin
      Outdated::Pin.new(repository.to_s, tag.to_s, commit).check("#{name}: #{repository}", @report)
    end
  end

  # The Python of the linters (.python-version): the newest minor release of CPython, or the one its hold names.
  class Python
    extend T::Sig

    # The repository whose release tags are the releases of CPython.
    REPOSITORY = 'python/cpython'
    private_constant :REPOSITORY

    # @param hold [Hash, nil] the Python hold, if there is one
    # @param report [Report]
    sig { params(hold: T.nilable(T::Hash[String, Object]), report: Outdated::Report).void }
    def initialize(hold, report)
      @hold = hold
      @report = report
      @current = T.let(File.read(File.join(Outdated::ROOT, '.python-version')).strip, String)
    end

    # Runs the checks.
    #
    # @return [void]
    sig { void }
    def check
      hold = @hold
      return check_newest unless hold

      @report.compare('Python in .python-version, held at', @current, hold.fetch('version').to_s)
      Hash.try_convert(hold.fetch('until_newer_than')).to_h.each { |name, version| waits(name.to_s, version.to_s) }
    end

    private

    # The Python is the newest minor release of CPython.
    #
    # @return [void]
    sig { void }
    def check_newest
      newest = Outdated::Upstream.version(Outdated::Upstream.tag(REPOSITORY).first)
      following = Outdated::Upstream.version("#{@current}.0").bump
      @report.compare('Python in .python-version', @current, newest.segments.first(2).join('.')) do
        Outdated::Upstream.tag_released(REPOSITORY) { |release| release >= following }
      end
    end

    # The hold is re-examined as soon as a package it waits for has a new release on PyPI.
    #
    # @param name [String] a Python package the hold waits for
    # @param version [String] the release of the package that the hold was checked against
    # @return [void]
    sig { params(name: String, version: String).void }
    def waits(name, version)
      waited = "#{name} on PyPI, which the Python hold waits for"
      @report.compare(waited, version, Outdated::Upstream.pypi(name)) do
        Outdated::Upstream.pypi_released_after(name, version)
      end
    end
  end

  # Runs every check.
  #
  # @return [Boolean] whether nothing is outdated
  sig { returns(T::Boolean) }
  def self.passed?
    report = Outdated::Report.new(Outdated::Report.cooldown)
    check(report)
    report.passed?
  end

  # Runs every check.
  #
  # @param report [Report]
  # @return [void]
  sig { params(report: Outdated::Report).void }
  def self.check(report)
    check_holds(report)
    check_workflows(report)
    check_releases(report)
  end

  # Every release binary of tools/releases.txt is the newest release of its tool.
  #
  # @param report [Report]
  # @return [void]
  sig { params(report: Outdated::Report).void }
  def self.check_releases(report)
    listing, status = Open3.capture2(File.join(Outdated::ROOT, 'script', 'install_tools.sh'), '--list')
    abort('script/install_tools.sh --list failed') unless status.success?
    listing.lines.each { |line| check_release(line.split.map(&:to_s), report) }
  end

  # A release binary of tools/releases.txt is the newest release of its tool.
  #
  # @param pin [Array(String, String, String)] the tool, its version and its repository
  # @param report [Report]
  # @return [void]
  sig { params(pin: T::Array[String], report: Outdated::Report).void }
  def self.check_release(pin, report)
    tool, version, repository = pin
    Outdated::Pin.new(repository.to_s, "v#{version}").check("tools/releases.txt: #{tool}", report)
  end

  # Checks the gems and the Rubies against their holds, and every hold that waits for a release.
  #
  # @param report [Report]
  # @return [void]
  sig { params(report: Outdated::Report).void }
  def self.check_holds(report)
    gem_holds, ruby_holds, python_hold = holds
    Outdated::Gems.new(gem_holds, report).check
    Outdated::Rubies.new(ruby_holds, workflows, report).check
    Outdated::Python.new(python_hold, report).check
    holds_until([*gem_holds, *ruby_holds], report)
  end

  # @return [Array(Hash, Hash, (Hash, nil))] the gem holds, the Ruby holds and the Python hold, if there is one
  sig do
    returns(
      [
        T::Hash[String, T::Hash[String, Object]],
        T::Hash[String, T::Hash[String, Object]],
        T.nilable(T::Hash[String, Object])
      ]
    )
  end
  def self.holds
    YAML.safe_load_file(File.join(Outdated::ROOT, 'script', 'outdated_holds.yml')).values_at('gems', 'ruby', 'python')
  end

  # @return [Hash{String => String}] the text of every workflow, by file name
  sig { returns(T::Hash[String, String]) }
  def self.workflows
    Dir[File.join(Outdated::ROOT, '.github', 'workflows', '*.yml')].to_h do |path|
      [File.basename(path), File.read(path)]
    end
  end

  # Checks the actions and the tools of every workflow.
  #
  # @param report [Report]
  # @return [void]
  sig { params(report: Outdated::Report).void }
  def self.check_workflows(report)
    checker = Outdated::Workflows.new(report)
    workflows.each { |name, text| checker.check(name, text) }
  end

  # Checks every hold that waits for a release of another gem.
  #
  # @param holds [Array<Array(String, Hash)>] the holds, each with what it holds
  # @param report [Report]
  # @return [void]
  sig { params(holds: T::Array[[String, T::Hash[String, Object]]], report: Outdated::Report).void }
  def self.holds_until(holds, report)
    holds.each { |held, hold| held_until(held, hold, report) }
  end

  # A hold that waits for a release of another gem is re-examined as soon as that gem has a new release.
  #
  # @param held [String] what the hold holds
  # @param hold [Hash] the hold
  # @param report [Report]
  # @return [void]
  sig { params(held: String, hold: T::Hash[String, Object], report: Outdated::Report).void }
  def self.held_until(held, hold, report)
    Hash.try_convert(hold.fetch('until_newer_than', {})).to_h.each do |name, version|
      report.compare_gem("#{name}, which hold #{held} waits for", name.to_s, version.to_s)
    end
  end
end

exit(Outdated.passed?)
