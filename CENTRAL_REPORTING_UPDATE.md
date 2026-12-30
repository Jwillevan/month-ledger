# Central Reporting compatibility update

This repository update implements compatibility with Central Reporting 1.4. Install the signed update using the existing application identity; do not uninstall to update. Open this application once to complete any migrations, then explicitly authorize the installed Central Reporting signer in its reporting settings. Enable this source separately in Central Reporting → Settings → Connected Apps and confirm successful synchronization.

The provider is read-only and disabled until granted. Disabling sharing prevents future reads. Source records are never modified by Central Reporting. Source-generated reports and raw records remain distinguishable. Historical bounds describe known available records, not an invented lifetime of activity. Normal application operation remains independent of Central Reporting.

Manual JSON reporting exports are a dated fallback, separate from application backup files. Import them with Central Reporting’s documented reporting contract version 1. Re-export for subsequent corrections; use smaller date ranges for large files.

The guarded tool/reporting_fixture.dart is exclusively for an isolated QA emulator with REPORTING_QA=true. It must never be used as a release build target. Release builds use lib/main.dart and no QA flags. Never publish fixture/debug APKs as stable updates.

Full consumer protocol and verification documentation is maintained in Jwillevan/central-reporting, docs/REPORTING_CONTRACT_V1.md and docs/UNIVERSAL_INTEGRATIONS.md. Physical-device/OEM background behavior requires verification on the intended device.
