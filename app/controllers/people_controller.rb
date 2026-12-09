class PeopleController < ApplicationController
  before_action :authenticate_user!
  before_action :set_person, only: [:show, :edit, :update, :destroy, :qr_code]
  after_action :verify_authorized

  # GET /people
  def index
    authorize Person
    @q = Person.ransack(params[:q])
    @pagy, @people = paginate(@q.result.order(:id).preload(:tags, memberships: :membership_periods))
    @active_person_ids = Person.active_on(Organization.today).where(id: @people.map(&:id)).pluck(:id).to_set
  end

  # GET /people/1
  def show
    authorize @person
  end

  # GET /people/1/qr_code
  # SVG membership card QR code, generated from the person's own card_data.
  def qr_code
    authorize @person, :show?
    svg = RQRCode::QRCode.new(@person.card_data).as_svg(module_size: 6, standalone: true, use_path: true)
    render body: svg, content_type: 'image/svg+xml'
  end

  # GET /people/new
  def new
    @person = Person.new
    authorize @person
    @person.phone_numbers.build
    @person.email_addresses.build
  end

  # GET /people/1/edit
  def edit
    authorize @person
  end

  # POST /people
  def create
    @person = Person.new(person_params)
    authorize @person

    respond_to do |format|
      if @person.save
        format.html { redirect_to @person, notice: 'Person was successfully created.' }
      else
        format.html { render :new }
      end
    end
  end

  # PATCH/PUT /people/1
  def update
    authorize @person
    respond_to do |format|
      if @person.update(person_params)
        format.html { redirect_to @person, notice: 'Person was successfully updated.' }
      else
        format.html { render :edit }
      end
    end
  end

  # DELETE /people/1
  def destroy
    authorize @person
    @person.destroy
    respond_to do |format|
      format.html { redirect_to people_url, notice: 'Person was successfully destroyed.' }
    end
  end

  private
    # Use callbacks to share common setup or constraints between actions.
    def set_person
      @person = Person.find(params[:id])
    end

    # Never trust parameters from the scary internet, only allow the white list through.
    def person_params
      params.require(:person).permit(:first_name, :middle_name, :last_name, :preferred_name,
                                     phone_numbers_attributes: [:person_id, :id, :phone_number,
                                                                :type_id, :primary?, :_destroy],
                                     email_addresses_attributes: [:person_id, :id, :email, :type_id,
                                                                  :primary?, :_destroy],
                                     tags_attributes: [:id, :_destroy])
    end
end
