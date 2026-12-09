module Admin
  class UsersController < BaseController
    before_action :set_user, only: [:edit, :update, :destroy, :resend_invitation, :deactivate, :reactivate]

    def index
      authorize User
      @users = User.order(:email)
    end

    def new
      @user = User.new
      authorize @user
    end

    def create
      @user = User.new
      authorize @user
      assign_checked_attributes(@user)
      @user.password = Devise.friendly_token(32)
      @user.invitation_pending = true

      if !@user.save
        render :new, status: :unprocessable_entity
      elsif @user.send_invitation
        redirect_to admin_users_path, notice: "#{@user.email} was invited as a #{@user.role}. They'll get an email with a link to choose a password."
      else
        redirect_to admin_users_path, alert: "#{@user.email} was created, but the invitation email couldn't be sent. #{invitation_fallback(@user)}"
      end
    end

    def resend_invitation
      authorize @user

      if @user.send_invitation
        redirect_to admin_users_path, notice: "The invitation was sent to #{@user.email}."
      else
        redirect_to admin_users_path, alert: "The invitation email to #{@user.email} couldn't be sent. #{invitation_fallback(@user)}"
      end
    end

    def deactivate
      authorize @user

      if @user.update(deactivated_at: Time.current)
        redirect_to admin_users_path, notice: "#{@user.email} was deactivated and can no longer sign in."
      else
        redirect_to admin_users_path, alert: @user.errors.full_messages.to_sentence
      end
    end

    def destroy
      authorize @user
      @user.discard
      redirect_to admin_users_path, notice: "#{@user.email} was deleted. Their email address can now be used for a new user."
    end

    def reactivate
      authorize @user

      if @user.update(deactivated_at: nil)
        redirect_to admin_users_path, notice: "#{@user.email} was reactivated and can sign in again."
      else
        redirect_to admin_users_path, alert: @user.errors.full_messages.to_sentence
      end
    end

    def edit
      authorize @user
    end

    def update
      authorize @user
      assign_checked_attributes(@user)

      if @user.save
        redirect_to admin_users_path, notice: "#{@user.email} was updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    private

    def invitation_fallback(user)
      if policy(user).set_password?
        'Use Resend invitation to try again, or set their password directly.'
      else
        'Use Resend invitation to try again.'
      end
    end

    def set_user
      @user = User.find(params[:id])
    end

    def assign_checked_attributes(user)
      assignable_roles = policy(user).assignable_roles
      user.assign_attributes(params.require(:user).permit(:email, :role))
      return unless user.role_changed? || user.new_record?
      return if assignable_roles.include?(user.role)

      raise Pundit::NotAuthorizedError, "can't assign the role #{user.role.inspect}"
    end
  end
end
