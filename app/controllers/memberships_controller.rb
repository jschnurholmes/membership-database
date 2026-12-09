class MembershipsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_membership, only: [:show, :edit, :update, :destroy]
  after_action :verify_authorized

  # GET /memberships
  def index
    authorize Membership
    @q = Membership.ransack(params[:q])
    respond_to do |format|
      format.html do
        @pagy, @memberships = paginate(@q.result.order(:id).preload(:membership_type, :mailing_preference, :members, :membership_periods))
        render :index
      end
      format.csv {send_csv Membership.to_csv}
    end
  end

  # GET /memberships/1
  def show
    authorize @membership
  end

  # GET /memberships/new
  def new
    @membership = Membership.new
    authorize @membership
    @membership.addresses.build
    @membership.membership_periods << MembershipPeriod.latest
  end

  # GET /memberships/1/edit
  def edit
    authorize @membership
  end

  # POST /memberships
  def create
    @membership = Membership.new(membership_params)
    authorize @membership
    @membership.membership_periods << MembershipPeriod.latest

    respond_to do |format|
      if @membership.save
        format.html { redirect_to @membership, notice: 'Membership was successfully created.' }
      else
        format.html { render :new }
      end
    end
  end

  # POST /memberships/1/renew
  def renew
    @membership = Membership.find(params.require(:id))
    authorize @membership, :renew?
    renewed = false

    Membership.transaction do
      @membership.membership_type = MembershipType.find(params[:membership_type_id]) if params[:membership_type_id].present?
      renewed = @membership.renew
      raise ActiveRecord::Rollback unless renewed
    end

    respond_to do |format|
      if renewed
        format.html{ redirect_to @membership, notice: "Membership for #{@membership.member_names} is valid for the period #{@membership.membership_periods.latest}" }
      else
        format.html{ redirect_to @membership, alert: "Membership could not be renewed: #{@membership.errors.full_messages.to_sentence}" }
      end
    end
  end

  # PATCH/PUT /memberships/1
  def update
    authorize @membership
    respond_to do |format|
      request_params = membership_params
      # Default to an empty array so we can delete all members from a membership
      # if needed.
      request_params[:member_ids] ||= []
      if @membership.update(request_params)
        format.html { redirect_to @membership, notice: 'Membership was successfully updated.' }
      else
        format.html { render :edit }
      end
    end
  end

  # DELETE /memberships/1
  def destroy
    authorize @membership
    @membership.destroy
    respond_to do |format|
      format.html { redirect_to memberships_url, notice: 'Membership was successfully destroyed.' }
    end
  end

  def current_and_potential_members
    latest_membership_period = @membership.membership_periods.latest == MembershipPeriod.latest

    Person.all.order(:last_name, :first_name, :middle_name).select do |person|
      if latest_membership_period
        @membership.members.include?(person) ||
            person.memberships.empty? ||
            person.memberships.latest.membership_periods.latest != MembershipPeriod.latest
      else
        !person.active? || @membership.members.include?(person)
      end
    end
  end
  helper_method :current_and_potential_members

  private
    # Use callbacks to share common setup or constraints between actions.
    def set_membership
      @membership = Membership.find(params[:id])
    end

    # Never trust parameters  from the scary internet, only allow the white list through.
    def membership_params
      params.require(:membership).permit(:membership_type_id, :membership_period_id, :mailing_preference_id,
                                         :member_ids => [],
                                         addresses_attributes: [:membership_id, :id, :address_type_id, :line_1,
                                                                :line_2, :city, :state_id, :zip_code, :_destroy])
    end
end
