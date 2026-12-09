module Admin
  class LookupListsController < BaseController
    before_action :set_record, only: [:edit, :update, :destroy]
    helper_method :model, :list_columns, :form_fields

    def index
      authorize model
      @records = model.order(:name)
      @uses = model.uses_by_id
      render 'admin/lookup_lists/index'
    end

    def new
      @record = model.new
      authorize @record
      render 'admin/lookup_lists/new'
    end

    def create
      @record = model.new(record_params)
      authorize @record

      if @record.save
        redirect_to polymorphic_path([:admin, model]), notice: "#{model.model_name.human} #{@record.name} was created."
      else
        render 'admin/lookup_lists/new', status: :unprocessable_entity
      end
    end

    def edit
      authorize @record
      render 'admin/lookup_lists/edit'
    end

    def update
      authorize @record

      if @record.update(record_params)
        redirect_to polymorphic_path([:admin, model]), notice: "#{model.model_name.human} #{@record.name} was updated."
      else
        render 'admin/lookup_lists/edit', status: :unprocessable_entity
      end
    end

    def destroy
      authorize @record

      if @record.destroy
        redirect_to polymorphic_path([:admin, model]), notice: "#{model.model_name.human} #{@record.name} was deleted."
      else
        redirect_to polymorphic_path([:admin, model]), alert: @record.errors.full_messages.to_sentence
      end
    end

    private

    def model
      raise NotImplementedError, "#{self.class} must define model"
    end

    def list_columns
      [:name]
    end

    def form_fields
      [:name]
    end

    def permitted_fields
      form_fields
    end

    def set_record
      @record = model.find(params[:id])
    end

    def record_params
      params.require(model.model_name.param_key).permit(*permitted_fields)
    end
  end
end
