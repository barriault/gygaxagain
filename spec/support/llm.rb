RSpec.configure do |config|
  config.before(:each) do
    Llm::Providers::Anthropic.reset_client! if defined?(Llm::Providers::Anthropic)

    # Default-stub the Anthropic API key so specs that stub WebMock requests
    # against api.anthropic.com don't have to do it themselves. Specs that
    # specifically test missing-key behavior can override this with their
    # own `allow(...).to receive(:dig).with(:anthropic, :api_key).and_return(nil)`.
    if defined?(Llm::Providers::Anthropic)
      allow(Rails.application.credentials).to receive(:dig).and_call_original
      allow(Rails.application.credentials).to receive(:dig).with(:anthropic, :api_key).and_return("sk-test")
    end
  end
end
