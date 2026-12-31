#' @importFrom httr GET status_code content
#' @importFrom jsonlite fromJSON
#' @importFrom tibble tibble
NULL

#' @name drs-client
#'
#' @title Generic GA4GH DRS client
#'
#' @description Functions for resolving DRS object metadata and access URLs
#'   against any server implementing the GA4GH DRS 1.1 specification, such as
#'   the `ga4gh-starter-kit-drs` reference implementation. These are
#'   independent of the AnVIL / DRS Hub resolution path implemented by
#'   `AnVILGCP::drs_hub()`, which performs server-side resolution and is used
#'   only when `backend = "anvil"` in [drs_resolve()].
#'
#' @param id `character(1)` DRS object id (not a full `drs://` URI).
#'
#' @param base_url `character(1)` scheme + host + port of the DRS server,
#'   e.g. `"http://localhost:4500"`. No trailing slash.
#'
#' @return `drs_get_object()` returns a `list` parsed from the server's JSON
#'   response, with at least `id`, `name`, `size`, `checksums`, and
#'   `access_methods`.
#'
#' @examples
#' if (interactive()) {
#'     obj <- drs_get_object(
#'         "1a570e4e-2489-4218-9333-f65549495872",
#'         "http://localhost:4500"
#'     )
#' }
#' @export
drs_get_object <- function(id, base_url) {
    stopifnot(
        is.character(id), length(id) == 1L, nzchar(id),
        is.character(base_url), length(base_url) == 1L, nzchar(base_url)
    )
    url <- paste0(.drs_strip_slash(base_url), "/ga4gh/drs/v1/objects/", id)
    response <- GET(url)
    .drs_stop_for_status(response, "drs_get_object", url)
    fromJSON(content(response, as = "text", encoding = "UTF-8"))
}

#' @rdname drs-client
#'
#' @param access_id `character(1)` the `access_id` associated with one of an
#'   object's `access_methods` entries (see [drs_get_object()]).
#'
#' @return `drs_get_access_url()` returns a `character(1)` URL from which the
#'   object's bytes can be fetched or streamed.
#'
#' @examples
#' if (interactive()) {
#'     drs_get_access_url(
#'         "1a570e4e-2489-4218-9333-f65549495872",
#'         "431f9fc6-baee-45f3-953e-6d0560a1659b",
#'         "http://localhost:4500"
#'     )
#' }
#' @export
drs_get_access_url <- function(id, access_id, base_url) {
    stopifnot(
        is.character(id), length(id) == 1L, nzchar(id),
        is.character(access_id), length(access_id) == 1L, nzchar(access_id),
        is.character(base_url), length(base_url) == 1L, nzchar(base_url)
    )
    url <- paste0(
        .drs_strip_slash(base_url), "/ga4gh/drs/v1/objects/", id,
        "/access/", access_id
    )
    response <- GET(url)
    .drs_stop_for_status(response, "drs_get_access_url", url)
    parsed <- fromJSON(content(response, as = "text", encoding = "UTF-8"))
    parsed$url
}

#' @rdname drs-client
#'
#' @param object a `list` as returned by [drs_get_object()], containing an
#'   `access_methods` element.
#'
#' @param type `character(1)` the access method `type` to prefer, default
#'   `"https"`.
#'
#' @return `drs_resolve_access()` returns a `character(1)` access URL,
#'   resolving a two-step `access_id` indirection when the chosen access
#'   method does not already embed an inline `access_url`.
#'
#' @export
drs_resolve_access <- function(object, base_url, type = "https") {
    methods <- object$access_methods
    if (is.null(methods) || !NROW(methods)) {
        if (drs_is_bundle(object)) {
            stop(
                "drs_resolve_access: object '", object$id, "' is a bundle ",
                "(has 'contents', not 'access_methods'); use ",
                "drs_bundle_contents() to list its children instead",
                call. = FALSE
            )
        }
        stop("drs_resolve_access: object has no access_methods", call. = FALSE)
    }
    chosen <- methods[methods$type == type, , drop = FALSE]
    if (!NROW(chosen)) {
        chosen <- methods[1L, , drop = FALSE]
    } else {
        chosen <- chosen[1L, , drop = FALSE]
    }
    inline_url <- chosen$access_url
    if (is.data.frame(inline_url)) {
        inline_url <- inline_url$url
    }
    if (!is.null(inline_url) && length(inline_url) && !is.na(inline_url) &&
        nzchar(inline_url)) {
        return(inline_url)
    }
    drs_get_access_url(object$id, chosen$access_id, base_url)
}

#' @rdname drs-client
#'
#' @description `drs_is_bundle()` reports whether an object (as returned by
#'   [drs_get_object()]) is a DRS bundle: it has a `contents` element
#'   (listing child objects) rather than `access_methods` (direct bytes).
#'   Bundles cannot be resolved to an access URL directly -- the cart UI
#'   should let the user drill into a bundle's children instead of offering
#'   it for immediate download.
#'
#' @return `drs_is_bundle()` returns `TRUE`/`FALSE`.
#'
#' @export
drs_is_bundle <- function(object) {
    !is.null(object$contents) && NROW(object$contents) > 0L
}

#' @rdname drs-client
#'
#' @description `drs_bundle_contents()` lists the immediate children of a
#'   bundle object, each identified by `id` (bare DRS id, suitable for
#'   another [drs_get_object()] call against the same `base_url`) and
#'   `drs_uri` (fully-qualified `drs://` URI, as needed by the `"anvil"`
#'   backend). A child may itself be a bundle; callers that want full
#'   recursive expansion should check [drs_is_bundle()] on each child after
#'   fetching its metadata, rather than assuming a single flat level.
#'
#' @return `drs_bundle_contents()` returns a `tibble` with columns `name`,
#'   `id`, `drs_uri`.
#'
#' @export
drs_bundle_contents <- function(object) {
    if (!drs_is_bundle(object)) {
        stop("drs_bundle_contents: object has no 'contents'", call. = FALSE)
    }
    contents <- object$contents
    tibble(
        name = contents$name,
        id = contents$id,
        drs_uri = vapply(contents$drs_uri, `[[`, character(1L), 1L)
    )
}

#' @rdname drs-client
#'
#' @description `drs_resolve()` is the single entry point the shopping cart
#'   app calls: given an id and a `backend`, it returns a one-row `tibble`
#'   with a consistent schema regardless of whether resolution happened via
#'   the generic two-hop GA4GH protocol (`backend = "starterkit"`) or via
#'   the Broad DRS Hub (`backend = "anvil"`, delegating to
#'   `AnVILGCP::drs_hub()`, which expects a full `drs://` URI and requires a
#'   `gcloud_access_token`).
#'
#' @param backend `character(1)`, one of `"starterkit"` or `"anvil"`.
#'
#' @param uri `character(1)` full `drs://...` URI, required when
#'   `backend = "anvil"`.
#'
#' @return `drs_resolve()` returns a one-row `tibble` with columns `id`,
#'   `name`, `size`, `accessUrl`, `backend`, `bucket`, `gsName`,
#'   `billingProject`. The last three are only populated for
#'   `backend = "anvil"`: `bucket`/`gsName` are the GCS bucket and object
#'   path underlying `drs_hub()`'s signed `accessUrl` (usable with
#'   `gcloud storage cp`, e.g. for large/requester-pays objects where a plain
#'   signed-URL fetch is impractical), and `billingProject` is the
#'   current workspace's billing project (`AnVILGCP::avworkspace_namespace()`),
#'   required as the `--billing-project` argument for requester-pays
#'   buckets. They are `NA` for `backend = "starterkit"`, which has no
#'   GCS bucket of its own.
#'
#' @export
drs_resolve <- function(id, base_url = NULL, backend = c("starterkit", "anvil"),
    uri = NULL) {
    backend <- match.arg(backend)
    if (identical(backend, "starterkit")) {
        if (is.null(base_url)) {
            stop("drs_resolve: 'base_url' is required for backend = 'starterkit'",
                call. = FALSE)
        }
        object <- drs_get_object(id, base_url)
        access_url <- drs_resolve_access(object, base_url)
        return(tibble(
            id = object$id, name = object$name, size = as.numeric(object$size),
            accessUrl = access_url, backend = "starterkit",
            bucket = NA_character_, gsName = NA_character_,
            billingProject = NA_character_
        ))
    }
    if (is.null(uri)) {
        stop("drs_resolve: 'uri' is required for backend = 'anvil'", call. = FALSE)
    }
    if (!requireNamespace("AnVILGCP", quietly = TRUE)) {
        stop("drs_resolve: backend = 'anvil' requires the AnVILGCP package",
            call. = FALSE)
    }
    resolved <- AnVILGCP::drs_hub(uri)
    billing_project <- tryCatch(
        AnVILGCP::avworkspace_namespace(),
        error = function(e) NA_character_
    )
    tibble(
        id = id, name = resolved$fileName, size = as.numeric(resolved$size),
        accessUrl = resolved$accessUrl, backend = "anvil",
        bucket = resolved$bucket, gsName = resolved$name,
        billingProject = billing_project
    )
}

.drs_strip_slash <- function(x) sub("/+$", "", x)

.drs_stop_for_status <- function(response, where, url) {
    code <- status_code(response)
    if (code >= 300) {
        stop(
            sprintf("%s: request to %s failed with status %d", where, url, code),
            call. = FALSE
        )
    }
    invisible(TRUE)
}
