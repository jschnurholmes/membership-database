class AccountPasswordsController < ApplicationController
  before_action :authenticate_user!

  def edit
    @user = current_user
  end

  def update
    @user = current_user
    password_params = params.require(:user).permit(:current_password, :password, :password_confirmation)

    if password_params[:password].blank?
      @user.errors.add(:password, :blank)
      render :edit, status: :unprocessable_entity
    elsif @user.update_with_password(password_params)
      bypass_sign_in(@user)
      redirect_to edit_account_password_path, notice: 'Your password was changed.'
    else
      render :edit, status: :unprocessable_entity
    end
  end
end
