module Admin
  class MembershipPeriodsController < BaseController
    before_action :set_membership_period, only: [:edit, :update, :destroy]

    def index
      authorize MembershipPeriod
      @membership_periods = MembershipPeriod
        .left_joins(:membership_records)
        .select('membership_periods.*, COUNT(membership_records.id) AS records_count')
        .group('membership_periods.id')
        .order(expiration_date: :desc)
      @latest_period = MembershipPeriod.latest
    end

    def new
      authorize MembershipPeriod
      @membership_period = MembershipPeriod.new
    end

    def create
      @membership_period = MembershipPeriod.new(membership_period_params)
      authorize @membership_period

      if @membership_period.save
        redirect_to admin_membership_periods_path, notice: "Membership period #{@membership_period} was created."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
      authorize @membership_period
    end

    def update
      authorize @membership_period

      if @membership_period.update(membership_period_params)
        redirect_to admin_membership_periods_path, notice: "Membership period #{@membership_period} was updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      authorize @membership_period

      if @membership_period.destroy
        redirect_to admin_membership_periods_path, notice: "Membership period #{@membership_period} was deleted."
      else
        redirect_to admin_membership_periods_path, alert: @membership_period.errors.full_messages.to_sentence
      end
    end

    private

    def set_membership_period
      @membership_period = MembershipPeriod.find(params[:id])
    end

    def membership_period_params
      params.require(:membership_period).permit(:effective_date, :expiration_date)
    end
  end
end
