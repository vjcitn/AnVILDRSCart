# In-process mock of the subset of the GA4GH DRS 1.1 API that
# AnVILDRSCart's "starterkit" backend uses: object metadata, the
# access_id two-hop, and byte streaming. Fixtures under ../fixtures and
# ../content were captured verbatim from a real ga4gh-starter-kit-drs
# container (see inst/ADRs/0005-mock-plumber-server.md).
#
# Launched via start_mock_drs_server(); not meant to be run directly with
# plumber::plumb() from an arbitrary working directory, since fixture/
# content locations are resolved from ANVILDRSCART_MOCK_FIXTURE_DIR /
# ANVILDRSCART_MOCK_CONTENT_DIR (set by the launcher) with a fallback to
# the installed package's inst/mockserver/{fixtures,content}.

library(plumber)

`%||%` <- function(x, y) if (is.null(x) || !nzchar(x)) y else x

.fixture_dir <- function() {
    d <- Sys.getenv("ANVILDRSCART_MOCK_FIXTURE_DIR", "")
    if (!nzchar(d)) {
        d <- system.file("mockserver/fixtures", package = "AnVILDRSCart")
    }
    d
}

.content_dir <- function() {
    d <- Sys.getenv("ANVILDRSCART_MOCK_CONTENT_DIR", "")
    if (!nzchar(d)) {
        d <- system.file("mockserver/content", package = "AnVILDRSCart")
    }
    d
}

# access_id -> object id, minted fresh each time an object with a
# non-inline access method is fetched, mirroring the ephemeral-token
# behavior observed in the real starter-kit server (ADR 0003).
.access_map <- new.env(parent = emptyenv())

.new_access_id <- function() {
    hex <- function(n) paste(sample(c(0:9, letters[1:6]), n, replace = TRUE), collapse = "")
    paste(hex(8), hex(4), hex(4), hex(4), hex(12), sep = "-")
}

.load_fixture <- function(id) {
    path <- file.path(.fixture_dir(), paste0(id, ".json"))
    if (!file.exists(path)) {
        return(NULL)
    }
    jsonlite::fromJSON(path, simplifyVector = TRUE)
}

.not_found <- function(res, msg) {
    res$status <- 404
    list(status_code = 404, msg = msg)
}

.has_inline_url <- function(access_url) {
    !is.null(access_url) && length(access_url) && !is.na(access_url) && nzchar(access_url)
}

#* @get /ga4gh/drs/v1/service-info
function() {
    list(
        id = "org.anvildrscart.mock",
        name = "AnVILDRSCart Mock DRS Service",
        description = paste(
            "In-process plumber mock of a subset of the GA4GH DRS API,",
            "backed by static fixtures captured from ga4gh-starter-kit-drs."
        ),
        environment = "test",
        version = "0.0.1",
        type = list(group = "org.ga4gh", artifact = "drs", version = "1.1.0")
    )
}

#* @get /ga4gh/drs/v1/objects/<id>
function(id, res) {
    obj <- .load_fixture(id)
    if (is.null(obj)) {
        return(.not_found(res, paste0("object with id '", id, "' not found")))
    }

    is_bundle <- !is.null(obj$contents) && NROW(obj$contents) > 0
    if (!is_bundle && !is.null(obj$access_methods)) {
        methods <- obj$access_methods
        url_col <- if (is.data.frame(methods$access_url)) {
            methods$access_url$url
        } else {
            methods$access_url
        }
        inline <- vapply(seq_len(NROW(methods)), function(i) {
            .has_inline_url(if (is.null(url_col)) NA_character_ else url_col[[i]])
        }, logical(1))
        for (i in which(!inline)) {
            new_id <- .new_access_id()
            assign(new_id, id, envir = .access_map)
            methods$access_id[i] <- new_id
        }
        obj$access_methods <- methods
    }
    obj
}

#* @get /ga4gh/drs/v1/objects/<id>/access/<access_id>
function(id, access_id, req, res) {
    owner <- if (exists(access_id, envir = .access_map, inherits = FALSE)) {
        get(access_id, envir = .access_map)
    } else {
        NULL
    }
    if (is.null(owner) || !identical(owner, id)) {
        return(.not_found(
            res,
            paste0("access_id '", access_id, "' not found for object '", id, "'")
        ))
    }
    list(url = sprintf(
        "http://%s/ga4gh/drs/v1/stream/%s/%s", req$HTTP_HOST, id, access_id
    ))
}

#* @get /ga4gh/drs/v1/stream/<id>/<access_id>
function(id, access_id, res) {
    owner <- if (exists(access_id, envir = .access_map, inherits = FALSE)) {
        get(access_id, envir = .access_map)
    } else {
        NULL
    }
    if (is.null(owner) || !identical(owner, id)) {
        return(.not_found(
            res,
            paste0("access_id '", access_id, "' not found for object '", id, "'")
        ))
    }
    path <- file.path(.content_dir(), id)
    if (!file.exists(path)) {
        return(.not_found(res, paste0("no content fixture for object '", id, "'")))
    }
    obj <- .load_fixture(id)
    res$setHeader("Content-Type", obj$mime_type %||% "application/octet-stream")
    res$body <- readBin(path, "raw", n = file.info(path)$size)
    res
}
