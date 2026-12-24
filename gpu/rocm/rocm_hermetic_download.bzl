"""Repository rule that provides a ROCm distribution, local or downloaded."""

_DISTRIBUTION_PATH = "rocm_dist"

_ROCM_PATH = "ROCM_PATH"
_ROCM_DISTRO_URL = "ROCM_DISTRO_URL"
_ROCM_DISTRO_HASH = "ROCM_DISTRO_HASH"

def _tpl_path(repository_ctx, labelname):
    """Returns the path to a template file."""
    return repository_ctx.path(Label("//gpu/rocm:{}".format(labelname)))

def _get_file_name(url):
    """Extracts filename from URL."""
    last_slash_index = url.rfind("/")
    return url[last_slash_index + 1:]

def _check_distro_env(name, value, description):
    """Fails if a variable required to download the distribution is not set."""
    if not value:
        fail(
            "{} environment variable is not set. ".format(name) +
            "Please set it to the {} of the ROCm distribution tarball, ".format(description) +
            "or set ROCM_PATH to use a local ROCm installation.",
        )

def _rocm_hermetic_download_impl(repository_ctx):
    """Symlinks a local ROCm or downloads and extracts a ROCm tarball."""
    rocm_path = repository_ctx.getenv(_ROCM_PATH, "")
    url = repository_ctx.getenv(_ROCM_DISTRO_URL, "")
    sha256 = repository_ctx.getenv(_ROCM_DISTRO_HASH, "")

    # Without a local ROCm, the distribution has to be downloaded
    if repository_ctx.getenv("TF_NEED_ROCM", "0") == "1" and not rocm_path:
        _check_distro_env(_ROCM_DISTRO_URL, url, "URL")
        _check_distro_env(_ROCM_DISTRO_HASH, sha256, "SHA256 hash")

    repository_ctx.file(".index")

    rocm_root = "invalid"

    if rocm_path:
        repository_ctx.symlink(rocm_path, _DISTRIBUTION_PATH)
        rocm_root = _DISTRIBUTION_PATH
    elif url and sha256:
        file_name = _get_file_name(url)
        print("Downloading {}".format(url))
        repository_ctx.report_progress("Downloading and extracting {}, expected hash is {}".format(url, sha256))

        repository_ctx.download_and_extract(
            url = url,
            output = _DISTRIBUTION_PATH,
            sha256 = sha256,
        )

        repository_ctx.delete(file_name)
        rocm_root = _DISTRIBUTION_PATH
    else:
        # Create an empty rocm_dist directory for dummy repos
        # This allows hipcc_configure to symlink it without errors
        repository_ctx.file(_DISTRIBUTION_PATH + "/.keep", "")

    # Create BUILD file from template
    repository_ctx.template(
        "BUILD",
        _tpl_path(repository_ctx, "rocm_dist.BUILD.tpl"),
        {
            "%{rocm_root}": rocm_root,
        },
    )

    # The tree is fixed by url and sha256, which lets --repo_contents_cache
    # share it across workspaces.
    if not rocm_path and url and sha256 and hasattr(repository_ctx, "repo_metadata"):
        return repository_ctx.repo_metadata(reproducible = True)
    return None

rocm_hermetic_download = repository_rule(
    implementation = _rocm_hermetic_download_impl,
    doc = """Provides a ROCm distribution, configured through environment variables:

  * `ROCM_PATH`: Local ROCm installation to use instead of downloading one.
  * `ROCM_DISTRO_URL`: URL of the ROCm distribution tarball to download.
  * `ROCM_DISTRO_HASH`: SHA256 hash of the ROCm distribution tarball.
  * `TF_NEED_ROCM`: If "1", either `ROCM_PATH` or both `ROCM_DISTRO_URL` and
    `ROCM_DISTRO_HASH` must be set. Otherwise a missing distribution results in
    a dummy repository.
""",
)
