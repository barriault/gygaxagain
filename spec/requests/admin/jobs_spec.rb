require "rails_helper"

RSpec.describe "Admin::Jobs", type: :request do
  before { host! "admin.gygaxagain.com" }

  let(:user) { create(:user) }

  describe "GET /jobs" do
    context "authenticated" do
      before { sign_in user }

      it "renders the Mission Control dashboard" do
        get "/jobs"

        expect(response).to have_http_status(:ok)
      end
    end

    context "unauthenticated" do
      it "redirects to apex sign-in" do
        get "/jobs"

        expect(response).to have_http_status(:found)
        expect(response.location).to start_with("http://gygaxagain.com/users/sign_in")
      end
    end
  end
end
