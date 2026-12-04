# Los errores se marcan con clases propias (ver Admin::FormHelper); sin wrapper extra.
ActionView::Base.field_error_proc = proc { |html_tag, _instance| html_tag }
