require "test_helper"

module Admin
  class CrypticsControllerTest < ActionDispatch::IntegrationTest
    setup { sign_in_as users(:one) }

    test "index links each cryptic to the detail frame" do
      cryptic = cryptics(:easy)

      get admin_cryptics_path

      assert_response :success
      assert_select "turbo-frame#cryptic_detail[data-controller=detail-transition]"
      assert_select "a[href=?][data-turbo-frame=cryptic_detail]", admin_cryptic_path(cryptic), text: cryptic.external_id
    end

    test "show renders the detail inside the frame" do
      cryptic = cryptics(:easy)

      get admin_cryptic_path(cryptic), headers: { "Turbo-Frame" => "cryptic_detail" }

      assert_response :success
      assert_select "turbo-frame#cryptic_detail", text: /#{cryptic.answer}/
    end

    test "index paginates the catalog" do
      create_extra_cryptics(Admin::CrypticsController::PER_PAGE)
      total = Cryptic.count

      get admin_cryptics_path

      assert_select ".admin-table tbody tr", count: Admin::CrypticsController::PER_PAGE
      assert_select ".admin-pagination a[href=?]", admin_cryptics_path(page: 2)

      get admin_cryptics_path(page: 2)

      assert_select ".admin-table tbody tr", count: total - Admin::CrypticsController::PER_PAGE
    end

    test "pagination hides first page arrow on the first page" do
      create_extra_cryptics(Admin::CrypticsController::PER_PAGE * 2)

      get admin_cryptics_path

      assert_select ".admin-pagination .first_page", count: 0
      assert_select ".admin-pagination span.previous_page.disabled[aria-disabled=true]"
      assert_select ".admin-pagination a.next_page[href=?][aria-label=?]", admin_cryptics_path(page: 2), "Página siguiente"
      assert_select ".admin-pagination a.last_page[href=?][aria-label=?]", admin_cryptics_path(page: 3), "Última página"
    end

    test "pagination shows every arrow on a middle page" do
      create_extra_cryptics(Admin::CrypticsController::PER_PAGE * 2)

      get admin_cryptics_path(page: 2)

      assert_select ".admin-pagination a.first_page[href=?][aria-label=?]", admin_cryptics_path(page: 1), "Primera página"
      assert_select ".admin-pagination a.previous_page[href=?]", admin_cryptics_path(page: 1)
      assert_select ".admin-pagination a.next_page[href=?]", admin_cryptics_path(page: 3)
      assert_select ".admin-pagination a.last_page[href=?]", admin_cryptics_path(page: 3)
      assert_select ".admin-pagination em.current[aria-current=page]", text: "2"
    end

    test "pagination hides last page arrow on the last page" do
      create_extra_cryptics(Admin::CrypticsController::PER_PAGE * 2)

      get admin_cryptics_path(page: 3)

      assert_select ".admin-pagination a.first_page[href=?]", admin_cryptics_path(page: 1)
      assert_select ".admin-pagination span.next_page.disabled"
      assert_select ".admin-pagination .last_page", count: 0
    end

    test "pagination shows a window of pages around the current one" do
      create_extra_cryptics(Admin::CrypticsController::PER_PAGE * 9)

      get admin_cryptics_path(page: 5)

      assert_select ".admin-pagination a[aria-label^='Página '], .admin-pagination em.current",
                    text: /\A\d+\z/, count: 5
      assert_select ".admin-pagination em.current", text: "5"
      assert_select ".admin-pagination a[href=?]", admin_cryptics_path(page: 3)
      assert_select ".admin-pagination a[href=?]", admin_cryptics_path(page: 7)
      assert_select ".admin-pagination .gap", count: 2
      assert_select ".admin-pagination a.admin-pagination__far", count: 2
    end

    test "index falls back to the first page on an invalid page" do
      get admin_cryptics_path(page: "abc")

      assert_response :success
      assert_select ".admin-table tbody tr", count: Cryptic.count
    end

    test "index filters by difficulty" do
      get admin_cryptics_path(q: { difficulty_eq: "medio" })

      assert_response :success
      assert_select ".admin-table tbody tr", count: 1
      assert_select "tr[id=?]", dom_id(cryptics(:medium))
      assert_select 'select[name="q[difficulty_eq]"] option[selected][value="medio"]'
    end

    test "pagination keeps the filters" do
      create_extra_cryptics(Admin::CrypticsController::PER_PAGE)

      get admin_cryptics_path(q: { difficulty_eq: "facil" })

      assert_select ".admin-pagination a[href=?]",
                    admin_cryptics_path(q: { difficulty_eq: "facil" }, page: 2)
    end

    test "index says when no cryptic matches the filters" do
      get admin_cryptics_path(q: { difficulty_eq: "avanzado" })

      assert_response :success
      assert_select ".admin-table", count: 0
      assert_select ".admin-empty", text: /Ningún críptico coincide/
    end

    test "index filters by puzzle type" do
      get admin_cryptics_path(q: { puzzle_type_eq: "oculta" })

      assert_response :success
      assert_select ".admin-table tbody tr", count: 1
      assert_select "tr[id=?]", dom_id(cryptics(:medium))
      assert_select 'select[name="q[puzzle_type_eq]"] option[selected][value="oculta"]'
    end

    test "index filters by status" do
      get admin_cryptics_path(
        q: { difficulty_eq: "facil", active_eq: "false" }
      )

      assert_response :success
      assert_select ".admin-table tbody tr", count: 1
      assert_select "tr[id=?]", dom_id(cryptics(:inactive))
      assert_select 'select[name="q[active_eq]"] option[selected][value="false"]'
    end

    test "index filters by source" do
      cryptics(:medium).update_columns(source: "propia")

      get admin_cryptics_path(q: { source_eq: "propia" })

      assert_response :success
      assert_select ".admin-table tbody tr", count: 1
      assert_select "tr[id=?]", dom_id(cryptics(:medium))
      assert_select 'select[name="q[source_eq]"] option[selected][value="propia"]'
      assert_select 'select[name="q[source_eq]"] option[value="test"]'
    end

    test "admin deactivates and reactivates a cryptic with turbo streams" do
      cryptic = cryptics(:easy)

      patch admin_cryptic_path(cryptic), params: { cryptic: { active: "false" } }, as: :turbo_stream

      assert_response :success
      assert_not cryptic.reload.active?
      assert_select "turbo-stream[action=update][target=cryptic_detail]"
      assert_select "button.admin-switch[role=switch][aria-checked=false]"
      assert_select "input[type=hidden][name=?][value=true]", "cryptic[active]"
      assert_select "turbo-stream[action=update][target=?]", dom_id(cryptic, :status)

      patch admin_cryptic_path(cryptic), params: { cryptic: { active: "true" } }

      assert_redirected_to admin_cryptic_path(cryptic)
      assert_predicate cryptic.reload, :active?
    end

    test "update only changes the activation" do
      cryptic = cryptics(:easy)

      patch admin_cryptic_path(cryptic), params: { cryptic: { active: "false", answer: "OTRA" } }

      assert_equal "SECRETO", cryptic.reload.answer
      assert_not cryptic.active?
    end

    test "score editor cannot change a cryptic" do
      sign_in_as users(:two)
      cryptic = cryptics(:easy)

      patch admin_cryptic_path(cryptic), params: { cryptic: { active: "false" } }

      assert_response :forbidden
      assert_predicate cryptic.reload, :active?
    end

    test "show includes play stats" do
      cryptic = cryptics(:easy)
      player = Player.create!(name: "Jugador")
      started = 2.minutes.ago
      Game.insert!({ player_id: player.id, cryptic_id: cryptic.id, status: "IN_PROGRESS",
                     started_at: started, solved_at: started + 75.seconds })

      get admin_cryptic_path(cryptic)

      assert_select ".admin-stats dd", text: "1"
      assert_select ".admin-stats dd", text: /100 %/
      assert_select ".admin-stats dd", text: "1 min 15 s"
    end

    test "show highlights the parts of the clue and tags the type" do
      cryptic = cryptics(:medium)

      get admin_cryptic_path(cryptic)

      assert_select ".admin-clue mark.admin-part--definition", text: /un animal de las corridas/
      assert_select ".admin-clue mark.admin-part--indicator", text: /esconde/
      assert_select ".admin-clue mark.admin-part--material", text: /Pato rosado/
      assert_select ".admin-tag--type", text: /Oculta/
      assert_select ".admin-tag--medio", text: /Medio/
      assert_select ".admin-answer__cell", count: 4
    end

    test "show renders the activation as an on/off switch" do
      get admin_cryptic_path(cryptics(:easy))

      assert_select "button.admin-switch[role=switch][aria-checked=true]", text: /ON/
      assert_select "input[type=hidden][name=?][value=false]", "cryptic[active]"
      assert_select "[id=?]", dom_id(cryptics(:easy), :activation_label), text: "Activo en el juego"
    end

    test "show warns why a cryptic is inactive" do
      cryptic = cryptics(:inactive)

      get admin_cryptic_path(cryptic)
      assert_select ".admin-note--warning", text: /Lo desactivó un administrador/

      cryptic.update_columns(deactivated_by_sync: true)
      get admin_cryptic_path(cryptic)
      assert_select ".admin-note--warning", text: /La sincronización lo desactivó/

      get admin_cryptic_path(cryptics(:easy))
      assert_select ".admin-note--warning", count: 0
    end

    test "show says when nobody played the cryptic" do
      get admin_cryptic_path(cryptics(:medium))

      assert_select ".admin-stats", text: /Todavía nadie lo jugó/
    end

    private

    def create_extra_cryptics(count)
      now = Time.current
      rows = Array.new(count) do |i|
        { external_id: "extra-#{i.to_s.rjust(3, "0")}", clue: "Pista #{i}", answer: "GATO",
          puzzle_type: "doble_definicion", difficulty: "facil", source: "test",
          created_at: now, updated_at: now }
      end
      Cryptic.insert_all!(rows)
    end
  end
end
