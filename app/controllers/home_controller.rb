class HomeController < ApplicationController
  def show
    @signed_in = current_user.present?
    no_store if @signed_in
  end
end
