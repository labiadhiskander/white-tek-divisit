<?php
// Serveur de développement : php -S 127.0.0.1:8080 -t <racine contenant divisit/> dev/router.php
// Reproduit les règles .htaccess (API, données interdites).
$path = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH);
$root = $_SERVER['DOCUMENT_ROOT'];
if (preg_match('#^(.*/divisit)/api/v1/#', $path, $m)) {
    chdir($root . $m[1] . '/api');
    require $root . $m[1] . '/api/index.php';
    return true;
}
if (preg_match('#/divisit/(data|api)(/|$)#', $path)) {
    http_response_code(403);
    return true;
}
header('Cross-Origin-Opener-Policy: same-origin');
header('Cross-Origin-Embedder-Policy: require-corp');
header("Content-Security-Policy: default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self' blob:; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; font-src 'self' data:; connect-src 'self'; media-src 'self' blob:; object-src 'none'; base-uri 'self'; frame-ancestors 'none'; form-action 'self'");
if (str_ends_with($path, '.wasm')) {
    header('Content-Type: application/wasm');
    readfile($root . $path);
    return true;
}
return false;
