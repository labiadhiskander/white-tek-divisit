# Dépendances et licences — WHITE-TEK DiVisit 1.0.0

Toutes les dépendances sont sous licences permissives (BSD, MIT, Apache 2.0) ou à copyleft faible
par fichier (MPL-2.0, uniquement trois paquets transitifs utilisés par la géolocalisation sous Linux).
Aucune dépendance GPL/LGPL. Les textes complets sont affichés dans l'application
(Paramètres › À propos › Licences) et dans le dossier de chaque paquet.

Ce tableau a été produit automatiquement à partir de `app/pubspec.lock` et des fichiers LICENSE
du cache pub (détection par motif de texte : à revérifier pour un audit juridique formel).

## Polices et composants embarqués

| Composant | Licence | Usage |
|---|---|---|
| Noto Sans (Regular, Bold, Italic), Noto Sans Math | SIL Open Font License 1.1 | Polices des rapports PDF (texte sélectionnable, symboles ≥ ≤ ±) |
| PDFium (via pdfrx) | BSD-3-Clause / Apache-2.0 | Affichage des plans PDF |

## Serveur de synchronisation (Python)

| Paquet | Version | Licence |
|---|---|---|
| fastapi | 0.168.0 | MIT |
| uvicorn | 0.56.0 | BSD-3-Clause |
| cryptography | 51.0.1 | Apache-2.0 / BSD-3-Clause |
| pytest (tests) | 9.2.0 | MIT |
| httpx (tests) | 0.29.0 | BSD-3-Clause |

## Application Flutter (Dart)

| Paquet | Version | Licence | Type |
|---|---|---|---|
| _fe_analyzer_shared | 111.0.0 | BSD-3-Clause | transitive |
| analyzer | 14.7.0 | BSD-3-Clause | transitive |
| android_file_picker | 2.4.1 | MIT | transitive |
| archive | 4.7.1 | MIT | directe |
| args | 2.7.0 | BSD-3-Clause | transitive |
| async | 2.13.1 | BSD-3-Clause | transitive |
| barcode | 2.2.9 | Apache-2.0 | transitive |
| bidi | 2.0.13 | MIT | transitive |
| boolean_selector | 2.1.2 | BSD-3-Clause | transitive |
| build | 5.0.0 | BSD-3-Clause | transitive |
| build_config | 1.4.0 | BSD-3-Clause | transitive |
| build_daemon | 4.1.7 | BSD-3-Clause | transitive |
| build_runner | 2.17.1 | BSD-3-Clause | directe |
| built_collection | 6.0.0 | BSD-3-Clause | transitive |
| built_value | 8.13.1 | BSD-3-Clause | transitive |
| characters | 1.4.1 | BSD-3-Clause | transitive |
| charcode | 1.4.0 | BSD-3-Clause | transitive |
| checked_yaml | 2.0.4 | BSD-3-Clause | transitive |
| cli_util | 0.6.2 | BSD-3-Clause | transitive |
| clock | 1.1.3 | Apache-2.0 | transitive |
| code_assets | 2.2.0 | BSD-3-Clause | transitive |
| collection | 1.19.1 | BSD-3-Clause | transitive |
| convert | 3.1.2 | BSD-3-Clause | transitive |
| cross_file | 0.3.5+5 | BSD-3-Clause | transitive |
| crypto | 3.0.8 | BSD-3-Clause | directe |
| cryptography | 2.9.0 | Apache-2.0 | directe |
| cupertino_ui | 1.1.8 | BSD-3-Clause | transitive |
| dart_style | 3.1.14 | BSD-3-Clause | transitive |
| dbus | 0.7.15 | MPL-2.0 | transitive |
| drift | 2.36.0 | MIT | directe |
| drift_dev | 2.36.0 | MIT | directe |
| drift_flutter | 0.3.1 | MIT | directe |
| fake_async | 1.3.3 | Apache-2.0 | transitive |
| ffi | 2.2.0 | BSD-3-Clause | transitive |
| ffi_leak_tracker | 0.1.2 | BSD-3-Clause | transitive |
| file | 7.0.1 | BSD-3-Clause | transitive |
| file_picker | 13.6.3 | MIT | directe |
| file_picker_darwin | 2.7.1 | MIT | transitive |
| file_picker_linux | 2.1.0 | MIT | transitive |
| file_picker_platform_interface | 4.5.0 | MIT | transitive |
| file_picker_web | 4.4.0 | MIT | transitive |
| file_selector_linux | 0.9.4+1 | BSD-3-Clause | transitive |
| file_selector_macos | 0.9.5+2 | BSD-3-Clause | transitive |
| file_selector_platform_interface | 2.7.0 | BSD-3-Clause | transitive |
| file_selector_windows | 0.9.3+6 | BSD-3-Clause | transitive |
| fixnum | 1.1.1 | BSD-3-Clause | transitive |
| flutter_lints | 6.0.0 | BSD-3-Clause | directe |
| flutter_plugin_android_lifecycle | 2.0.35 | BSD-3-Clause | transitive |
| flutter_secure_storage | 11.2.0 | BSD-3-Clause | directe |
| flutter_secure_storage_darwin | 0.4.3 | BSD-3-Clause | transitive |
| flutter_secure_storage_linux | 3.0.3 | BSD-3-Clause | transitive |
| flutter_secure_storage_platform_interface | 2.1.1 | BSD-3-Clause | transitive |
| flutter_secure_storage_web | 2.1.1 | BSD-3-Clause | transitive |
| flutter_secure_storage_windows | 4.2.2 | BSD-3-Clause | transitive |
| geoclue | 0.1.1 | MPL-2.0 | transitive |
| geolocator | 14.2.0 | MIT | directe |
| geolocator_android | 5.3.0 | MIT | transitive |
| geolocator_apple | 2.5.0 | MIT | transitive |
| geolocator_linux | 0.3.0 | MIT | transitive |
| geolocator_platform_interface | 4.5.0 | MIT | transitive |
| geolocator_web | 4.2.0 | MIT | transitive |
| geolocator_windows | 0.3.0 | MIT | transitive |
| glob | 2.2.0 | BSD-3-Clause | transitive |
| graphs | 2.3.2 | BSD-3-Clause | transitive |
| gsettings | 0.2.8 | MPL-2.0 | transitive |
| hooks | 2.2.0 | BSD-3-Clause | transitive |
| http | 1.7.0 | BSD-3-Clause | directe |
| http_methods | 1.1.1 | Apache-2.0 | transitive |
| http_multi_server | 3.2.3 | BSD-3-Clause | transitive |
| http_parser | 4.1.3 | BSD-3-Clause | transitive |
| image | 4.13.1 | MIT | directe |
| image_picker | 1.2.4 | Apache-2.0 | directe |
| image_picker_android | 0.8.13+25 | Apache-2.0 | transitive |
| image_picker_for_web | 3.1.1 | BSD-3-Clause | transitive |
| image_picker_ios | 0.8.13+16 | Apache-2.0 | transitive |
| image_picker_linux | 0.2.2 | BSD-3-Clause | transitive |
| image_picker_macos | 0.2.2+1 | BSD-3-Clause | transitive |
| image_picker_platform_interface | 2.11.2 | BSD-3-Clause | transitive |
| image_picker_windows | 0.2.2 | BSD-3-Clause | transitive |
| intl | 0.20.3 | BSD-3-Clause | directe |
| io | 1.1.0 | BSD-3-Clause | transitive |
| jni | 1.2.1 | BSD-3-Clause | transitive |
| jni_flutter | 1.1.0 | BSD-3-Clause | transitive |
| jni_util | 1.0.0 | BSD-3-Clause | transitive |
| json_annotation | 4.12.0 | BSD-3-Clause | transitive |
| leak_tracker | 11.0.2 | BSD-3-Clause | transitive |
| leak_tracker_flutter_testing | 3.0.10 | BSD-3-Clause | transitive |
| leak_tracker_testing | 3.0.2 | BSD-3-Clause | transitive |
| lints | 6.1.0 | BSD-3-Clause | transitive |
| listen | 1.0.1 | BSD-3-Clause | transitive |
| local_auth | 3.0.3 | BSD-3-Clause | directe |
| local_auth_android | 2.3.2 | BSD-3-Clause | transitive |
| local_auth_darwin | 2.1.0 | BSD-3-Clause | transitive |
| local_auth_platform_interface | 1.1.0 | BSD-3-Clause | transitive |
| local_auth_windows | 2.0.2 | BSD-3-Clause | transitive |
| logging | 1.3.0 | BSD-3-Clause | transitive |
| matcher | 0.12.20 | BSD-3-Clause | transitive |
| material_color_utilities | 0.13.0 | Apache-2.0 | transitive |
| material_ui | 1.13.0 | BSD-3-Clause | transitive |
| meta | 1.19.0 | BSD-3-Clause | transitive |
| mime | 2.1.0 | BSD-3-Clause | transitive |
| mobile_scanner | 7.5.1 | BSD-3-Clause | directe |
| native_toolchain_c | 0.19.6 | BSD-3-Clause | transitive |
| objective_c | 9.6.4 | BSD-3-Clause | transitive |
| package_config | 3.0.0 | BSD-3-Clause | transitive |
| package_info_plus | 10.2.2 | BSD-3-Clause | transitive |
| package_info_plus_platform_interface | 4.1.0 | BSD-3-Clause | transitive |
| path | 1.9.1 | BSD-3-Clause | directe |
| path_parsing | 1.1.0 | MIT | transitive |
| path_provider | 2.1.6 | BSD-3-Clause | directe |
| path_provider_android | 2.3.1 | BSD-3-Clause | transitive |
| path_provider_foundation | 2.6.0 | BSD-3-Clause | transitive |
| path_provider_linux | 2.2.2 | BSD-3-Clause | transitive |
| path_provider_platform_interface | 2.1.3 | BSD-3-Clause | transitive |
| path_provider_windows | 2.3.0 | BSD-3-Clause | transitive |
| pdf | 3.13.1 | Apache-2.0 | directe |
| pdf_widget_wrapper | 1.0.4 | Apache-2.0 | transitive |
| pdfium_dart | 0.4.4 | MIT | transitive |
| pdfium_flutter | 0.4.4 | MIT | transitive |
| pdfrx | 3.7.0 | MIT | directe |
| pdfrx_engine | 0.10.7 | MIT | transitive |
| petitparser | 7.3.0 | MIT | transitive |
| platform | 3.2.0 | BSD-3-Clause | transitive |
| plugin_platform_interface | 2.1.8 | BSD-3-Clause | transitive |
| pool | 1.5.3 | BSD-3-Clause | transitive |
| posix | 6.5.4 | MIT | transitive |
| printing | 5.15.1 | Apache-2.0 | directe |
| process | 5.0.6 | BSD-3-Clause | transitive |
| pub_semver | 2.2.1 | BSD-3-Clause | transitive |
| pubspec_parse | 1.7.0 | BSD-3-Clause | transitive |
| qr | 3.0.3 | BSD-3-Clause | transitive |
| qr_flutter | 4.1.0 | BSD-3-Clause | directe |
| recase | 4.1.0 | BSD-2-Clause | transitive |
| record_use | 1.1.1 | BSD-3-Clause | transitive |
| rxdart | 0.28.0 | Apache-2.0 | transitive |
| share_plus | 13.3.1 | BSD-3-Clause | directe |
| share_plus_platform_interface | 7.2.0 | BSD-3-Clause | transitive |
| shared_preferences | 2.5.6 | BSD-3-Clause | directe |
| shared_preferences_android | 2.5.5 | BSD-3-Clause | transitive |
| shared_preferences_foundation | 2.6.2 | BSD-3-Clause | transitive |
| shared_preferences_linux | 2.4.1 | BSD-3-Clause | transitive |
| shared_preferences_platform_interface | 2.4.2 | BSD-3-Clause | transitive |
| shared_preferences_web | 2.4.3 | BSD-3-Clause | transitive |
| shared_preferences_windows | 2.4.1 | BSD-3-Clause | transitive |
| shelf | 1.4.3 | BSD-3-Clause | directe |
| shelf_router | 1.1.5 | Apache-2.0 | directe |
| shelf_web_socket | 3.0.0 | BSD-3-Clause | transitive |
| source_gen | 4.3.1 | BSD-3-Clause | transitive |
| source_span | 1.10.2 | BSD-3-Clause | transitive |
| sqlcipher_flutter_libs | 0.7.0+eol | Apache-2.0 | transitive |
| sqlite3 | 3.9.3 | MIT | directe |
| sqlite3_flutter_libs | 0.6.0+eol | MIT | transitive |
| sqlparser | 0.46.0 | MIT | transitive |
| stack_trace | 1.12.2 | BSD-3-Clause | transitive |
| stream_channel | 2.1.4 | BSD-3-Clause | transitive |
| stream_transform | 2.1.2 | BSD-3-Clause | transitive |
| string_scanner | 1.4.1 | BSD-3-Clause | transitive |
| synchronized | 3.6.1+3 | MIT | transitive |
| term_glyph | 1.2.2 | BSD-3-Clause | transitive |
| test_api | 0.7.14 | BSD-3-Clause | transitive |
| typed_data | 1.4.0 | BSD-3-Clause | transitive |
| url_launcher | 6.3.3 | BSD-3-Clause | directe |
| url_launcher_android | 6.3.35 | BSD-3-Clause | transitive |
| url_launcher_ios | 6.4.2 | BSD-3-Clause | transitive |
| url_launcher_linux | 3.2.3 | BSD-3-Clause | transitive |
| url_launcher_macos | 3.2.6 | BSD-3-Clause | transitive |
| url_launcher_platform_interface | 2.3.2 | BSD-3-Clause | transitive |
| url_launcher_web | 2.4.3 | BSD-3-Clause | transitive |
| url_launcher_windows | 3.1.7 | BSD-3-Clause | transitive |
| uuid | 4.7.0 | MIT | directe |
| vector_math | 2.4.3 | BSD-3-Clause | transitive |
| vm_service | 15.4.0 | BSD-3-Clause | transitive |
| watcher | 1.2.1 | BSD-3-Clause | transitive |
| web | 1.1.2 | BSD-3-Clause | transitive |
| web_socket | 1.0.1 | BSD-3-Clause | transitive |
| web_socket_channel | 3.0.3 | BSD-3-Clause | transitive |
| win32 | 6.4.0 | BSD-3-Clause | transitive |
| windows_file_picker | 2.2.0 | MIT | transitive |
| xdg_directories | 1.1.0 | BSD-3-Clause | transitive |
| xml | 7.2.0 | MIT | directe |
| yaml | 3.1.4 | MIT | transitive |
| yaml_edit | 2.2.4 | BSD-3-Clause | transitive |
