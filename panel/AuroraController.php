<?php

namespace Pterodactyl\Http\Controllers\Admin;

use Illuminate\Http\JsonResponse;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\View\View;
use Pterodactyl\Http\Controllers\Controller;

/**
 * Ptero Aurora — page de personnalisation du thème dans l'admin.
 *
 * Le serveur web n'a pas les droits root : cette page écrit une demande
 * (storage/app/aurora/pending.json) que le service systemd
 * « ptero-aurora-panel » applique avec `ptero-aurora panel-sync`,
 * après avoir revalidé chaque valeur.
 *
 * Installé et mis à jour par `ptero-aurora apply` — ne pas modifier ici.
 */
class AuroraController extends Controller
{
    private const HEX = 'regex:/^#[0-9a-fA-F]{6}$/';
    private const URL = 'regex:/^https?:\/\/[^"\'\s<>()]+$/';

    private function dir(): string
    {
        return storage_path('app/aurora');
    }

    private function readJson(string $file): array
    {
        $path = $this->dir() . '/' . $file;
        if (!is_file($path)) {
            return [];
        }
        $data = json_decode((string) file_get_contents($path), true);

        return is_array($data) ? $data : [];
    }

    private function writeJson(string $file, array $data): bool
    {
        $flags = JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE;

        return @file_put_contents($this->dir() . '/' . $file, json_encode($data, $flags)) !== false;
    }

    public function index(): View
    {
        return view('admin.aurora.index', [
            'theme' => $this->readJson('theme.json'),
            'presets' => $this->readJson('presets.json'),
            'status' => $this->readJson('status.json'),
        ]);
    }

    public function status(): JsonResponse
    {
        return response()->json($this->readJson('status.json'));
    }

    public function update(Request $request): RedirectResponse
    {
        $data = $request->validate([
            'PRESET' => ['nullable', 'string', 'regex:/^[a-z0-9_-]{1,30}$/'],
            'PANEL_NAME' => ['nullable', 'string', 'max:40', 'not_regex:/["\\\\$`<>\r\n]/'],
            'LOGO_URL' => ['nullable', 'string', 'max:500', self::URL],
            'LOGO_FILE' => ['nullable', 'file', 'mimes:png,jpg,jpeg,webp,gif', 'max:2048'],
            'BG_URL' => ['nullable', 'string', 'max:500', self::URL],
            'BG_FILE' => ['nullable', 'file', 'mimes:png,jpg,jpeg,webp,gif', 'max:6144'],
            'ACCENT' => ['required', self::HEX],
            'ACCENT_2' => ['required', self::HEX],
            'BACKGROUND' => ['required', self::HEX],
            'SURFACE' => ['required', self::HEX],
            'TEXT' => ['required', self::HEX],
            'RADIUS' => ['required', 'integer', 'min:0', 'max:40'],
            'FONT' => ['nullable', 'string', 'max:40', 'regex:/^[A-Za-z0-9 ]*$/'],
            'CUSTOM_CSS' => ['nullable', 'string', 'max:20000'],
        ], [
            'PANEL_NAME.not_regex' => 'Le nom ne doit pas contenir " \\ $ ` < > ni de retour à la ligne.',
            '*.regex' => 'Valeur invalide pour :attribute.',
        ]);

        if (!is_dir($this->dir() . '/uploads')) {
            @mkdir($this->dir() . '/uploads', 0755, true);
        }

        $current = $this->readJson('theme.json');

        $pending = [
            'PRESET' => $data['PRESET'] ?? 'custom',
            'PANEL_NAME' => trim($data['PANEL_NAME'] ?? ''),
            'LOGO' => $this->resolveImage($request, 'LOGO', 'LOGO_FILE', 'LOGO_URL', 'REMOVE_LOGO', $current),
            'BG_IMAGE' => $this->resolveImage($request, 'BG_IMAGE', 'BG_FILE', 'BG_URL', 'REMOVE_BG', $current),
            'ACCENT' => strtolower($data['ACCENT']),
            'ACCENT_2' => strtolower($data['ACCENT_2']),
            'BACKGROUND' => strtolower($data['BACKGROUND']),
            'SURFACE' => strtolower($data['SURFACE']),
            'TEXT' => strtolower($data['TEXT']),
            'RADIUS' => (string) $data['RADIUS'],
            'FONT' => trim($data['FONT'] ?? ''),
            'GLASS' => $request->boolean('GLASS') ? 'yes' : 'no',
            'ADMIN_DARK' => $request->boolean('ADMIN_DARK') ? 'yes' : 'no',
            'CUSTOM_CSS' => $data['CUSTOM_CSS'] ?? '',
            'REBUILD' => $request->boolean('REBUILD') ? '1' : '0',
        ];

        if (!$this->writeJson('pending.json', $pending)) {
            return redirect()->route('admin.aurora')
                ->withInput()
                ->with('aurora_error', 'Impossible d\'écrire dans storage/app/aurora (droits ?). Lance : ptero-aurora apply');
        }

        $this->writeJson('status.json', [
            'state' => 'queued',
            'message' => $pending['REBUILD'] === '1'
                ? 'En attente… recompilation complète des couleurs (~5 min).'
                : 'En attente d\'application…',
            'at' => time(),
        ]);
        @touch($this->dir() . '/request');

        return redirect()->route('admin.aurora')->with('aurora_saved', true);
    }

    /**
     * Fichier envoyé > URL saisie > suppression > valeur actuelle.
     */
    private function resolveImage(Request $request, string $key, string $fileField, string $urlField, string $removeField, array $current): string
    {
        $currentValue = (string) ($current[$key] ?? '');

        if ($request->boolean($removeField)) {
            return '';
        }

        $file = $request->file($fileField);
        if ($file !== null && $file->isValid()) {
            $prefix = strtolower($key) === 'logo' ? 'logo' : 'background';
            $ext = strtolower($file->extension() ?: 'png');
            foreach (glob($this->dir() . '/uploads/' . $prefix . '-*') ?: [] as $old) {
                @unlink($old);
            }
            $name = $prefix . '-' . time() . '.' . $ext;
            $file->move($this->dir() . '/uploads', $name);

            return $this->dir() . '/uploads/' . $name;
        }

        $url = trim((string) $request->input($urlField, ''));
        if ($url !== '') {
            return $url;
        }

        // Champ URL vidé alors que la valeur actuelle était une URL : suppression.
        if (preg_match('#^https?://#', $currentValue)) {
            return '';
        }

        return $currentValue;
    }
}
