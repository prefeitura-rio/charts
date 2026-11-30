# Chart release: release.yaml runs `release`, and the pre-bump hooks of cog.toml run `prepare`.
#
#   nu scripts/ci.nu release            bump, package and publish every chart that needs it
#   nu scripts/ci.nu prepare <version>  write the version into ./Chart.yaml

# Stop the script with a message.
def fail [message: string]: nothing -> error {
    error make {
        msg: $message
        label: {
            text: $message
            span: (metadata $message).span
        }
    }
}

# Run an external command and return its output, or stop with its error.
def checked [label: string, command: closure]: nothing -> string {
    let result = do $command | complete

    if $result.exit_code != 0 {
        fail $'($label) failed: ($result.stderr | str trim) ($result.stdout | str trim)'
    }

    $result.stdout
}

# Create a temporary directory and return its path.
def temp-directory []: nothing -> oneof<string, error> {
    try {
        mktemp --directory
    } catch {
        fail 'Cannot create a temporary directory'
    }
}

# Remove a directory and everything in it.
def remove-directory [path: path]: nothing -> nothing {
    try {
        rm --recursive --force $path
    } catch {
        fail $'Cannot remove ($path)'
    }
}

# Return the next tag of a chart, or null when no commit needs a release.
def next-tag [chart: string]: nothing -> oneof<string, nothing, error> {
    let result = cog bump --package $chart --auto --dry-run | complete
    let no_commit = $result.exit_code == 1 and $result.stderr =~ 'No conventional commit found to bump current version'
    let no_bump = $result.exit_code == 0 and $result.stdout =~ 'No conventional commits found for .* that required a bump'

    if $no_commit or $no_bump {
        return null
    }

    if $result.exit_code != 0 {
        fail $'cog bump --dry-run failed for ($chart): ($result.stderr | str trim) ($result.stdout | str trim)'
    }

    let tag = $result.stdout | str trim | lines | last | str trim

    if $tag !~ $"^($chart)-v\\d+\\.\\d+\\.\\d+$" {
        fail $'cog returned the tag "($tag)" for ($chart), which is not ($chart)-v<major>.<minor>.<patch>'
    }

    $tag
}

# Return the latest release tag of a chart that HEAD contains, or null.
def latest-tag [chart: string]: nothing -> oneof<string, nothing, error> {
    checked 'git tag' { git tag --list $'($chart)-v*' --sort=-v:refname --merged HEAD }
    | lines
    | where $it =~ $"^($chart)-v\\d+\\.\\d+\\.\\d+$"
    | get --optional 0
}

# Return the changelog section of a tag, or a plain line when the chart has none.
def release-notes [changelog: path, tag: string]: nothing -> oneof<string, error> {
    if not ($changelog | path exists) {
        return $'Release ($tag).'
    }

    let sections = try {
        open --raw $changelog
        | split row '- - -'
        | where $it =~ $'## ($tag) '
    } catch {
        fail $'Cannot read ($changelog)'
    }

    if ($sections | is-empty) {
        return $'Release ($tag).'
    }

    $sections | first | str trim
}

# Tell whether the registry has a chart version, and stop on any error but a missing version.
def published [reference: string, version: string]: nothing -> oneof<bool, error> {
    let result = helm show chart $reference --version $version | complete

    if $result.exit_code == 0 {
        return true
    }

    if $result.stderr =~ ': not found' {
        return false
    }

    fail $'Cannot read ($reference):($version): ($result.stderr | str trim)'
}

# Package a tag from its own source, so later commits cannot change the chart.
def package-tag [release: record<chart: string, path: string, tag: string, version: string>]: nothing -> nothing {
    let work = temp-directory
    let archive = $'($work)/source.tar'

    try {
        checked 'git archive' { git archive --output $archive $release.tag $release.path } | ignore
        checked 'tar' { tar --extract --file $archive --directory $work } | ignore

        let source = [$work $release.path] | path join
        let chart = open ([$source Chart.yaml] | path join)

        if $chart.version != $release.version {
            fail $'The Chart.yaml of ($release.tag) has the version ($chart.version), not ($release.version)'
        }

        checked 'helm package' { helm package $source --dependency-update --destination packaged } | ignore
        release-notes ([$source CHANGELOG.md] | path join) $release.tag | save --force $'packaged/($release.tag).md'
    } catch {|error|
        remove-directory $work
        fail $'Cannot package ($release.tag): ($error.msg)'
    }

    remove-directory $work
}

# Download a published chart and write its notes, so a rerun can still make its GitHub release.
def fetch-published [oci: string, release: record<chart: string, path: string, tag: string, version: string>]: nothing -> nothing {
    let work = temp-directory

    checked 'helm pull' { helm pull $'($oci)/($release.chart)' --version $release.version --destination packaged } | ignore

    let changelog = git show $'($release.tag):($release.path)/CHANGELOG.md' | complete

    if $changelog.exit_code == 0 {
        try {
            $changelog.stdout | save --force $'($work)/CHANGELOG.md'
        } catch {
            remove-directory $work
            fail $'Cannot write the changelog of ($release.tag)'
        }
    }

    try {
        release-notes $'($work)/CHANGELOG.md' $release.tag | save --force $'packaged/($release.tag).md'
    } catch {|error|
        remove-directory $work
        fail $'Cannot write the notes of ($release.tag): ($error.msg)'
    }

    remove-directory $work
}

# Write the release version into Chart.yaml of the current package.
def "main prepare" [
    version: string # The next version.
]: nothing -> nothing {
    try {
        open --raw Chart.yaml
        | str replace --regex '(?m)^version: .*$' $'version: ($version)'
        | save --force Chart.yaml
    } catch {
        fail $'Cannot write the version ($version) to ((pwd)/Chart.yaml)'
    }
}

# Bump the charts that need a release, push the tags once, then upload what the registry lacks.
def "main release" []: nothing -> nothing {
    let registry = $env.REGISTRY? | default 'ghcr.io'
    let owner = $env.GITHUB_REPOSITORY_OWNER? | default 'prefeitura-rio'
    let oci = $'oci://($registry)/($owner)/charts'
    let known = try {
        open cog.toml
        | get monorepo.packages
        | transpose chart spec
        | each {|row| {chart: $row.chart path: $row.spec.path} }
    } catch {
        fail 'Cannot read the packages of cog.toml'
    }
    let dirty = checked 'git status' { git status --porcelain } | str trim

    if ($dirty | is-not-empty) {
        fail $'The working tree is not clean:(char nl)($dirty)'
    }

    let plan = $known
    | insert tag {|row| next-tag $row.chart }
    | where tag != null

    git config user.name $env.GIT_AUTHOR_NAME?
    git config user.email $env.GIT_AUTHOR_EMAIL?

    for row in $plan {
        checked 'cog bump' { cog bump --package $row.chart --auto --skip-ci } | print
    }

    remove-directory packaged

    try {
        mkdir packaged
    } catch {
        fail 'Cannot create the packaged directory'
    }

    let releases = $known
    | insert tag {|row| latest-tag $row.chart }
    | where tag != null
    | insert version {|row| $row.tag | str replace $'($row.chart)-v' '' }
    | insert present {|row| published $'($oci)/($row.chart)' $row.version }

    for row in $releases {
        if $row.present {
            fetch-published $oci $row
        } else {
            package-tag $row
        }
    }

    if ($plan | is-not-empty) {
        checked 'git push' { git push --atomic origin HEAD:main ...($plan | get tag) } | print
    }

    for row in ($releases | where not present) {
        checked 'helm push' { helm push $'packaged/($row.chart)-($row.version).tgz' $oci } | print
    }
}

def main []: nothing -> nothing {
    help main
}
