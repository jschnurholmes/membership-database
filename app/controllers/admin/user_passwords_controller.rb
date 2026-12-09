module Admin
  class UserPasswordsController < BaseController
    before_action :set_user

    def edit
      authorize @user, :set_password?
      @new_password = SecureRandom.alphanumeric(20)
    end

    def update
      authorize @user, :set_password?
      @new_password = params.dig(:user, :password).to_s
      @user.password = @new_password
      @user.invitation_pending = false

      if @user.save
        redirect_to admin_users_path, notice: "The password for #{@user.email} was changed, and they were signed out everywhere."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    private

    def set_user
      @user = User.find(params[:user_id])
    end
  end
end
