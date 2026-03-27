# Live Photo CLI

macOS-only Swift CLI that converts a source video into a Live Photo pair and imports it into Photos as one asset.

## Usage

```bash
swift run live-photo make --input /absolute/path/to/video.mp4 --time 0 --duration 3
```

Arguments:

- `--input` absolute or `~`-expanded path to the source video
- `--time` still-frame timestamp in seconds, default `0`
- `--duration` target motion duration in seconds, default `3`

The tool:

1. resolves a clip window around `--time`
2. extracts the still image at the requested timestamp
3. writes a Live Photo JPEG with MakerApple key `17`
4. writes a paired `.mov` with a shared content identifier
5. adds the still-image-time timed metadata track to the `.mov`
6. imports both resources into Photos as one Live Photo asset

## Live Photo Requirements

The generated asset follows the structure used by Apple Live Photos:

- a JPEG resource with `kCGImagePropertyMakerAppleDictionary["17"] = <content identifier>`
- a paired `.mov` resource with top-level QuickTime metadata `com.apple.quicktime.content.identifier = <same identifier>`
- a timed metadata track entry `mdta/com.apple.quicktime.still-image-time`
- both resources imported together into Photos as `.photo` and `.pairedVideo`

Compatibility notes:

- motion duration is targeted at 3 seconds
- still image time is clamped into the resolved clip
- source orientation is preserved
- audio is kept when present
- iPhone Lock Screen eligibility is best-effort because Apple does not publish a full validation spec for programmatically generated Live Photos

## Verification

Automated coverage includes:

- command parsing tests
- clip window resolution tests
- integration test that verifies JPEG and MOV metadata against the sample video

## Photos Access

The first real import requires Photos read/write permission for the running process.

If the CLI prints:

`Photos access was denied. Allow access for this process in System Settings > Privacy & Security > Photos.`

grant access and rerun the command.
