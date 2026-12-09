Rails.application.routes.draw do
  # Process-alive check for the ALB target group. Does not touch the database.
  get 'up' => 'rails/health#show', as: :rails_health_check

  # Deeper check for a CloudWatch alarm, not the ALB - also verifies the database.
  get 'up/db' => 'health#db'

  devise_for :users
  resource :account_password, path: 'account/password', only: [:edit, :update]

  resources :memberships do
    member do
      post 'renew', to: 'memberships#renew'
    end
  end

  resources :people do
    member do
      get 'qr_code', to: 'people#qr_code'
    end
  end

  get 'reports',                     to: 'reports#index', as: :reports
  get 'reports/:report/filters',     to: 'reports#filters', as: :report_filters
  get 'reports/:report/filters/members',
                                     to: 'reports#filter_members', as: :report_filter_members
  get 'reports/address_list',        to: 'reports#address_list', as: :reports_address_list
  post 'reports/address_list',       to: 'reports#address_list'
  get 'reports/email_list',          to: 'reports#email_list', as: :reports_email_list
  post 'reports/email_list',         to: 'reports#email_list'
  get 'reports/member_directory',    to: 'reports#member_directory', as: :reports_member_directory
  post 'reports/member_directory',   to: 'reports#member_directory'
  get 'reports/member_list',         to: 'reports#member_list', as: :reports_member_list
  post 'reports/member_list',        to: 'reports#member_list'
  get 'reports/membership_cards',    to: 'reports#membership_cards', as: :reports_membership_cards
  post 'reports/membership_cards',   to: 'reports#membership_cards'

  namespace :admin do
    resources :membership_periods, except: :show
    resources :tags, except: :show
    resources :mailing_preferences, except: :show
    resources :states, except: :show
    resources :address_types, except: :show
    resources :email_types, except: :show
    resources :phone_types, except: :show
    resource :report_visibility, only: [:edit, :update]
    resources :membership_types, except: :show do
      member do
        patch :restore
      end
    end
    resources :users, only: [:index, :new, :create, :edit, :update, :destroy] do
      member do
        post :resend_invitation
        patch :deactivate
        patch :reactivate
      end
      resource :password, only: [:edit, :update], controller: 'user_passwords'
    end
  end

  root 'memberships#index'

  # The priority is based upon order of creation: first created -> highest priority.
  # See how all your routes lay out with "rake routes".

  # You can have the root of your site routed with "root"
  # root 'welcome#index'

  # Example of regular route:
  #   get 'products/:id' => 'catalog#view'

  # Example of named route that can be invoked with purchase_url(id: product.id)
  #   get 'products/:id/purchase' => 'catalog#purchase', as: :purchase

  # Example resource route (maps HTTP verbs to controller actions automatically):
  #   resources :products

  # Example resource route with options:
  #   resources :products do
  #     member do
  #       get 'short'
  #       post 'toggle'
  #     end
  #
  #     collection do
  #       get 'sold'
  #     end
  #   end

  # Example resource route with sub-resources:
  #   resources :products do
  #     resources :comments, :sales
  #     resource :seller
  #   end

  # Example resource route with more complex sub-resources:
  #   resources :products do
  #     resources :comments
  #     resources :sales do
  #       get 'recent', on: :collection
  #     end
  #   end

  # Example resource route with concerns:
  #   concern :toggleable do
  #     post 'toggle'
  #   end
  #   resources :posts, concerns: :toggleable
  #   resources :photos, concerns: :toggleable

  # Example resource route within a namespace:
  #   namespace :admin do
  #     # Directs /admin/products/* to Admin::ProductsController
  #     # (app/controllers/admin/products_controller.rb)
  #     resources :products
  #   end
end
