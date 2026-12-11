# frozen_string_literal: true

require "hanami/slice/routing/middleware/stack"

RSpec.describe Hanami::Slice::Routing::Middleware::Stack do
  subject(:stack) { described_class.new }

  let(:first) { Class.new }
  let(:second) { Class.new }
  let(:third) { Class.new }
  let(:added) { Class.new }

  def middleware_classes
    stack.map(&:first)
  end

  describe "#use" do
    before do
      stack.use(first).use(second).use(third)
    end

    it "adds the middleware at the end" do
      stack.use(added)

      expect(middleware_classes).to eq [first, second, third, added]
    end

    it "adds the middleware just before the middleware given to `before:`" do
      stack.use(added, before: third)

      expect(middleware_classes).to eq [first, second, added, third]
    end

    it "adds the middleware first when the middleware given to `before:` is first" do
      stack.use(added, before: first)

      expect(middleware_classes).to eq [added, first, second, third]
    end

    it "adds the middleware just after the middleware given to `after:`" do
      stack.use(added, after: first)

      expect(middleware_classes).to eq [first, added, second, third]
    end
  end
end
