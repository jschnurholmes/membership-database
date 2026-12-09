module Admin
  class TagsController < BaseController
    before_action :set_tag, only: [:edit, :update, :destroy]

    def index
      authorize Tag
      @tags = Tag
        .left_joins(:people)
        .select('tags.*, COUNT(people_tags.person_id) AS people_with_tag')
        .group('tags.id')
        .order(:name)
    end

    def new
      @tag = Tag.new
      authorize @tag
    end

    def create
      @tag = Tag.new(tag_params)
      authorize @tag

      if @tag.save
        redirect_to admin_tags_path, notice: "Tag #{@tag.name} was created."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
      authorize @tag
    end

    def update
      authorize @tag

      if @tag.update(tag_params)
        redirect_to admin_tags_path, notice: "Tag #{@tag.name} was updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      authorize @tag

      if @tag.destroy
        redirect_to admin_tags_path, notice: "Tag #{@tag.name} was deleted."
      else
        redirect_to admin_tags_path, alert: @tag.errors.full_messages.to_sentence
      end
    end

    private

    def set_tag
      @tag = Tag.find(params[:id])
    end

    def tag_params
      permitted = params.require(:tag).permit(:name, :color, :priority)
      permitted[:color] = nil unless params.dig(:tag, :colored) == '1'
      permitted
    end
  end
end
