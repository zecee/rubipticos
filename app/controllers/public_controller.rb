class PublicController < ApplicationController
  allow_unauthenticated_access

  include PlayerIdentification

  before_action :redirect_blocked_player

  layout "public"
end
