# typed: strong

# Signatures for the parts of the lint_roller API that lib/ calls. The gem ships no Sorbet signatures, so the RBI
# Tapioca generates for it leaves every parameter and return value untyped; lib/ is `typed: strong`, which forbids
# calling methods on untyped values.

# The classes are keyword Structs, and Tapioca declares their constructors with a single rest parameter; a
# signature has to keep that shape.

class LintRoller::About
  class << self
    sig { params(_arg0: T.anything).returns(LintRoller::About) }
    def new(*_arg0); end
  end
end

class LintRoller::Rules
  class << self
    sig { params(_arg0: T.anything).returns(LintRoller::Rules) }
    def new(*_arg0); end
  end
end
