# Match Rack's static-file MIME type when Propshaft serves the ICO in development.
Mime::Type.register "image/vnd.microsoft.icon", :ico
