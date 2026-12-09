module Admin
  class MembershipTypesController < BaseController
    before_action :set_membership_type, only: [:edit, :update, :destroy]

    def index
      authorize MembershipType
      @hide_deleted = params[:hide_deleted] == '1'
      types = @hide_deleted ? MembershipType.all : MembershipType.with_discarded
      @membership_types = types
        .left_joins(:memberships)
        .select('membership_types.*, COUNT(memberships.id) AS memberships_in_use')
        .group('membership_types.id')
        .order(:name)
    end

    def new
      authorize MembershipType
      @membership_type = MembershipType.new
    end

    def create
      @membership_type = MembershipType.new(membership_type_params)
      authorize @membership_type

      if @membership_type.save
        redirect_to admin_membership_types_path, notice: "Membership type #{@membership_type} was created."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
      authorize @membership_type
    end

    def update
      authorize @membership_type

      if @membership_type.update(membership_type_params)
        redirect_to admin_membership_types_path, notice: "Membership type #{@membership_type} was updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      authorize @membership_type
      @membership_type.discard
      redirect_to admin_membership_types_path, notice: "Membership type #{@membership_type} was deleted."
    end

    def restore
      @membership_type = MembershipType.with_discarded.find(params[:id])
      authorize @membership_type
      @membership_type.undiscard
      redirect_to admin_membership_types_path, notice: "Membership type #{@membership_type} was restored."
    end

    private

    def set_membership_type
      @membership_type = MembershipType.find(params[:id])
    end

    def membership_type_params
      params.require(:membership_type).permit(:name, :cost)
    end
  end
end
