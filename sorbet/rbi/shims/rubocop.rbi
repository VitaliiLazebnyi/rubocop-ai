# typed: strong

# Signatures for the parts of the RuboCop, rubocop-ast and parser APIs that lib/ calls. These gems ship no
# Sorbet signatures, so the RBIs Tapioca generates for them leave every parameter and return value
# untyped; lib/ is `typed: strong`, which forbids calling methods on untyped values.

class Parser::Source::Comment
  sig { returns(String) }
  def text; end

  sig { returns(Parser::Source::Map) }
  def loc; end
end

class Parser::Source::Map
  sig { returns(Parser::Source::Range) }
  def expression; end
end

class Parser::Source::Range
  # An empty range at the beginning of this one.
  sig { returns(Parser::Source::Range) }
  def begin; end

  # A range whose ends are moved by the given numbers of characters.
  sig { params(begin_pos: Integer, end_pos: Integer).returns(Parser::Source::Range) }
  def adjust(begin_pos: 0, end_pos: 0); end
end

class RuboCop::AST::ProcessedSource
  sig { returns(T::Array[Parser::Source::Comment]) }
  def comments; end
end

class RuboCop::Cop::Base
  sig { params(config: T.nilable(RuboCop::Config), options: T.nilable(T::Hash[Symbol, T.anything])).void }
  def initialize(config = nil, options = nil); end

  # The name of the cop with its department (+AI/AdverbSpam+).
  sig { returns(String) }
  def cop_name; end

  sig { returns(RuboCop::AST::ProcessedSource) }
  def processed_source; end

  # The settings of the cop, whose values are YAML values (scalars, arrays and hashes).
  sig { returns(T::Hash[String, Object]) }
  def cop_config; end

  # The options are +message:+ (a String) and +severity:+ (a Symbol). They are declared together because
  # rubocop-md, a development dependency, wraps the method in one that takes +**options+, and that is the
  # definition Tapioca finds.
  sig do
    params(
      node_or_range: T.any(Parser::Source::Comment, Parser::Source::Range, RuboCop::AST::Node),
      options: T.nilable(T.any(String, Symbol)),
      block: T.nilable(T.proc.params(corrector: RuboCop::Cop::Corrector).void)
    ).void
  end
  def add_offense(node_or_range, **options, &block); end
end

class RuboCop::Cop::Corrector < ::Parser::Source::TreeRewriter
  # Inherited from Parser::Source::TreeRewriter; RuboCop's corrector also accepts nodes and comments.
  sig do
    params(range: T.any(Parser::Source::Comment, Parser::Source::Range, RuboCop::AST::Node), content: String)
      .returns(T.self_type)
  end
  def replace(range, content); end

  # Inherited from Parser::Source::TreeRewriter; RuboCop's corrector also accepts nodes and comments.
  sig do
    params(range: T.any(Parser::Source::Comment, Parser::Source::Range, RuboCop::AST::Node)).returns(T.self_type)
  end
  def remove(range); end
end

class RuboCop::Config
  # A configuration maps cop and department names to their settings, whose values are arbitrary YAML.
  sig { params(hash: T::Hash[String, T.anything], loaded_path: T.nilable(String)).void }
  def initialize(hash = {}, loaded_path = nil); end

  sig { void }
  def make_excludes_absolute; end

  # Delegated to the underlying Hash (def_delegators), hence the forwarding parameters; only
  # `merge(other_config)` is called, which merges the settings of +other_config+ into a new Hash.
  sig do
    params(args: RuboCop::Config, kwargs: T.anything, block: T.nilable(T.proc.void))
      .returns(T::Hash[String, T.anything])
  end
  def merge(*args, **kwargs, &block); end

  sig { returns(T.nilable(String)) }
  def loaded_path; end
end

class RuboCop::ConfigLoader
  class << self
    sig { params(absolute_path: String).returns(T::Hash[String, T.anything]) }
    def load_yaml_configuration(absolute_path); end

    sig { returns(RuboCop::Config) }
    def default_configuration; end

    sig { params(_arg0: RuboCop::Config).returns(RuboCop::Config) }
    def default_configuration=(_arg0); end
  end
end
