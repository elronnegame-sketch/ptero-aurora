{{-- Ptero Aurora — page de personnalisation (installée par ptero-aurora, ne pas modifier ici) --}}
@extends('layouts.admin')

@php
    $t = $theme ?? [];
    $v = fn ($key, $default = '') => old($key, $t[$key] ?? $default);
    $isUrl = fn ($val) => is_string($val) && preg_match('#^https?://#', $val);
    $state = $status['state'] ?? null;
@endphp

@section('title')
    Thème Aurora
@endsection

@section('content-header')
    <h1>Thème Aurora<small>Personnalise l'apparence de ton panel.</small></h1>
    <ol class="breadcrumb">
        <li><a href="{{ route('admin.index') }}">Admin</a></li>
        <li class="active">Thème Aurora</li>
    </ol>
@endsection

@section('content')
<style>
    .au-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(150px, 1fr)); gap: 14px; }
    .au-field label { display: block; font-weight: 600; margin-bottom: 6px; }
    .au-color { display: flex; align-items: center; gap: 8px; }
    .au-color input[type=color] { width: 44px; height: 36px; padding: 0; border: none; background: none; cursor: pointer; }
    .au-color input[type=text] { font-family: monospace; }
    .au-presets { display: flex; flex-wrap: wrap; gap: 10px; }
    .au-preset { border: 2px solid transparent; border-radius: 12px; padding: 8px 12px; cursor: pointer;
                 display: flex; align-items: center; gap: 8px; background: rgba(127,127,127,.12); color: inherit; }
    .au-preset.active { border-color: var(--au-accent, #8b5cf6); }
    .au-swatch { width: 34px; height: 18px; border-radius: 6px; }
    .au-preview { border-radius: var(--pv-radius, 12px); padding: 22px; color: var(--pv-text); min-height: 210px;
                  background: radial-gradient(400px 200px at 0% 0%, color-mix(in srgb, var(--pv-accent) 30%, transparent), transparent 70%), var(--pv-bg);
                  font-family: var(--pv-font, inherit); position: relative; overflow: hidden; }
    .au-preview .pv-card { background: var(--pv-surface); border-radius: var(--pv-radius); padding: 16px; margin-top: 14px;
                           border: 1px solid color-mix(in srgb, var(--pv-text) 10%, transparent); }
    .au-preview .pv-title { font-size: 22px; font-weight: 800; display: flex; align-items: center; gap: 10px;
                            background: linear-gradient(90deg, var(--pv-text), var(--pv-accent), var(--pv-accent2));
                            -webkit-background-clip: text; background-clip: text; color: transparent; }
    .au-preview .pv-title img { height: 34px; width: auto; }
    .au-preview .pv-btn { display: inline-block; margin-top: 12px; padding: 8px 18px; color: #fff; font-weight: 600;
                          border-radius: calc(var(--pv-radius) * .7);
                          background: linear-gradient(135deg, var(--pv-accent), var(--pv-accent2)); }
    .au-preview .pv-input { margin-top: 10px; padding: 8px 10px; border-radius: calc(var(--pv-radius) * .7);
                            background: color-mix(in srgb, var(--pv-bg) 75%, #000); opacity: .9;
                            border: 1px solid color-mix(in srgb, var(--pv-text) 14%, transparent); }
    .au-img { max-height: 70px; max-width: 100%; border-radius: 8px; margin-bottom: 8px; background: rgba(127,127,127,.15); padding: 6px; }
    .au-status { display: flex; align-items: center; gap: 10px; }
    #au-custom-css { font-family: monospace; min-height: 160px; }
</style>

<div class="row">
    <div class="col-xs-12">
        @if (session('aurora_error'))
            <div class="alert alert-danger">{{ session('aurora_error') }}</div>
        @endif
        @if ($errors->any())
            <div class="alert alert-danger">
                <ul style="margin:0;padding-left:18px">
                    @foreach ($errors->all() as $error)<li>{{ $error }}</li>@endforeach
                </ul>
            </div>
        @endif
        @if (empty($t))
            <div class="alert alert-warning">
                Configuration du thème introuvable. Sur le serveur, lance : <code>ptero-aurora apply --css-only</code>
            </div>
        @endif

        <div class="box" id="au-status-box" style="{{ $state ? '' : 'display:none' }}">
            <div class="box-body au-status">
                <i id="au-status-icon" class="fa fa-fw"></i>
                <span id="au-status-text">{{ $status['message'] ?? '' }}</span>
            </div>
        </div>
    </div>
</div>

<form action="{{ route('admin.aurora.update') }}" method="POST" enctype="multipart/form-data" id="au-form">
    @csrf
    <input type="hidden" name="PRESET" id="au-preset-input" value="{{ $v('PRESET', 'custom') }}">

    <div class="row">
        {{-- Colonne gauche : réglages --}}
        <div class="col-md-7">
            <div class="box">
                <div class="box-header with-border"><h3 class="box-title"><i class="fa fa-id-card-o"></i> Identité</h3></div>
                <div class="box-body">
                    <div class="form-group">
                        <label for="au-name">Nom du panel</label>
                        <input type="text" class="form-control" id="au-name" name="PANEL_NAME" maxlength="40"
                               value="{{ $v('PANEL_NAME') }}" placeholder="Mon Hébergeur">
                        <p class="help-block">Affiché sur la page de connexion, dans la barre du haut, l'onglet et l'admin.</p>
                    </div>
                    <div class="row">
                        <div class="col-sm-6 form-group">
                            <label>Logo</label><br>
                            @if (!empty($t['LOGO_URL']))
                                <img src="{{ $t['LOGO_URL'] }}" class="au-img" alt="Logo actuel">
                            @endif
                            <input type="file" name="LOGO_FILE" id="au-logo-file" accept="image/png,image/jpeg,image/webp,image/gif">
                            <input type="text" class="form-control" name="LOGO_URL" id="au-logo-url" style="margin-top:8px"
                                   placeholder="ou URL https://…" value="{{ old('LOGO_URL', $isUrl($t['LOGO'] ?? '') ? $t['LOGO'] : '') }}">
                            <div class="checkbox"><label><input type="checkbox" name="REMOVE_LOGO" value="1"> Retirer le logo (mascotte par défaut)</label></div>
                            <p class="help-block">PNG, JPG, WEBP ou GIF, 2 Mo max.</p>
                        </div>
                        <div class="col-sm-6 form-group">
                            <label>Image de fond</label><br>
                            @if (!empty($t['BG_URL']))
                                <img src="{{ $t['BG_URL'] }}" class="au-img" alt="Fond actuel">
                            @endif
                            <input type="file" name="BG_FILE" accept="image/png,image/jpeg,image/webp,image/gif">
                            <input type="text" class="form-control" name="BG_URL" style="margin-top:8px"
                                   placeholder="ou URL https://…" value="{{ old('BG_URL', $isUrl($t['BG_IMAGE'] ?? '') ? $t['BG_IMAGE'] : '') }}">
                            <div class="checkbox"><label><input type="checkbox" name="REMOVE_BG" value="1"> Retirer l'image de fond</label></div>
                            <p class="help-block">6 Mo max. Un voile sombre est ajouté pour garder le texte lisible.</p>
                        </div>
                    </div>
                </div>
            </div>

            <div class="box">
                <div class="box-header with-border"><h3 class="box-title"><i class="fa fa-paint-brush"></i> Couleurs</h3></div>
                <div class="box-body">
                    <label>Presets</label>
                    <div class="au-presets" id="au-presets" style="margin-bottom:16px"></div>
                    <div class="au-grid">
                        @foreach ([
                            'ACCENT' => 'Couleur principale',
                            'ACCENT_2' => 'Couleur secondaire',
                            'BACKGROUND' => 'Fond',
                            'SURFACE' => 'Cartes',
                            'TEXT' => 'Texte',
                        ] as $key => $label)
                            <div class="au-field">
                                <label for="au-{{ $key }}">{{ $label }}</label>
                                <div class="au-color">
                                    <input type="color" data-key="{{ $key }}" value="{{ $v($key, '#000000') }}">
                                    <input type="text" class="form-control" id="au-{{ $key }}" name="{{ $key }}"
                                           data-key="{{ $key }}" value="{{ $v($key, '#000000') }}" maxlength="7">
                                </div>
                            </div>
                        @endforeach
                    </div>
                </div>
            </div>

            <div class="box">
                <div class="box-header with-border"><h3 class="box-title"><i class="fa fa-sliders"></i> Style</h3></div>
                <div class="box-body">
                    <div class="row">
                        <div class="col-sm-6 form-group">
                            <label for="au-radius">Arrondi des coins : <span id="au-radius-val">{{ $v('RADIUS', 12) }}</span> px</label>
                            <input type="range" id="au-radius" name="RADIUS" min="0" max="40" value="{{ $v('RADIUS', 12) }}">
                        </div>
                        <div class="col-sm-6 form-group">
                            <label for="au-font">Police (Google Fonts)</label>
                            <input type="text" class="form-control" id="au-font" name="FONT" list="au-fonts"
                                   value="{{ $v('FONT', 'Poppins') }}" placeholder="vide = police système">
                            <datalist id="au-fonts">
                                @foreach (['Poppins','Inter','Montserrat','Outfit','Nunito','Rubik','Space Grotesk','Sora','Manrope','Plus Jakarta Sans','Lexend','Exo 2','Orbitron','Ubuntu'] as $font)
                                    <option value="{{ $font }}">
                                @endforeach
                            </datalist>
                        </div>
                    </div>
                    <input type="hidden" name="GLASS" value="0">
                    <div class="checkbox"><label><input type="checkbox" name="GLASS" value="1" {{ $v('GLASS', 'yes') === 'yes' || old('GLASS') === '1' ? 'checked' : '' }}> Effet verre dépoli sur les cartes</label></div>
                    <input type="hidden" name="ADMIN_DARK" value="0">
                    <div class="checkbox"><label><input type="checkbox" name="ADMIN_DARK" value="1" {{ $v('ADMIN_DARK', 'yes') === 'yes' || old('ADMIN_DARK') === '1' ? 'checked' : '' }}> Thème sombre pour l'administration</label></div>
                </div>
            </div>

            <div class="box">
                <div class="box-header with-border"><h3 class="box-title"><i class="fa fa-code"></i> CSS personnalisé</h3></div>
                <div class="box-body">
                    <textarea class="form-control" id="au-custom-css" name="CUSTOM_CSS" spellcheck="false"
                              placeholder="/* Ajouté après le thème */">{{ old('CUSTOM_CSS', $t['CUSTOM_CSS'] ?? '') }}</textarea>
                </div>
            </div>
        </div>

        {{-- Colonne droite : aperçu + enregistrement --}}
        <div class="col-md-5">
            <div class="box" style="position:sticky;top:60px">
                <div class="box-header with-border"><h3 class="box-title"><i class="fa fa-eye"></i> Aperçu</h3></div>
                <div class="box-body">
                    <div class="au-preview" id="au-preview">
                        <div class="pv-title">
                            <img id="pv-logo" src="{{ $t['LOGO_URL'] ?? '' }}" alt="" style="{{ empty($t['LOGO_URL']) ? 'display:none' : '' }}">
                            <span id="pv-name">{{ $v('PANEL_NAME') ?: 'Pterodactyl' }}</span>
                        </div>
                        <div class="pv-card">
                            <div style="opacity:.7;font-size:12px;letter-spacing:.08em">NOM D'UTILISATEUR</div>
                            <div class="pv-input">admin</div>
                            <span class="pv-btn">Connexion</span>
                        </div>
                    </div>
                    <p class="help-block" style="margin-top:10px">Les couleurs de cette page d'admin changent aussi en direct.</p>
                </div>
                <div class="box-footer">
                    <input type="hidden" name="REBUILD" value="0">
                    <div class="checkbox">
                        <label><input type="checkbox" name="REBUILD" id="au-rebuild" value="1">
                            Recompiler toutes les couleurs du panel
                        </label>
                        <p class="help-block">
                            Nécessaire pour que les couleurs touchent toute l'interface client.
                            Prend ~5 min ; le panel peut être indisponible pendant la compilation.
                            Sans cette case, le changement est appliqué en quelques secondes.
                        </p>
                    </div>
                    <button type="submit" class="btn btn-primary btn-block"><i class="fa fa-check"></i> Enregistrer et appliquer</button>
                </div>
            </div>
        </div>
    </div>
</form>
@endsection

@section('footer-scripts')
    @parent
    <script>
    (function () {
        var presets = @json(array_values($presets ?? []));
        var initial = @json(array_intersect_key($t, array_flip(['ACCENT','ACCENT_2','BACKGROUND','SURFACE','TEXT'])));
        var statusUrl = @json(route('admin.aurora.status'));
        var colorKeys = ['ACCENT', 'ACCENT_2', 'BACKGROUND', 'SURFACE', 'TEXT'];
        var cssVar = { ACCENT: '--au-accent', ACCENT_2: '--au-accent-2', BACKGROUND: '--au-bg', SURFACE: '--au-surface', TEXT: '--au-text' };
        var pvVar = { ACCENT: '--pv-accent', ACCENT_2: '--pv-accent2', BACKGROUND: '--pv-bg', SURFACE: '--pv-surface', TEXT: '--pv-text' };
        var hexRe = /^#[0-9a-fA-F]{6}$/;
        var preview = document.getElementById('au-preview');
        var rebuild = document.getElementById('au-rebuild');
        var presetInput = document.getElementById('au-preset-input');

        function textInput(key) { return document.querySelector('input[type=text][data-key="' + key + '"]'); }
        function colorInput(key) { return document.querySelector('input[type=color][data-key="' + key + '"]'); }

        function paint() {
            colorKeys.forEach(function (key) {
                var val = textInput(key).value;
                if (!hexRe.test(val)) return;
                preview.style.setProperty(pvVar[key], val);
                document.documentElement.style.setProperty(cssVar[key], val);
            });
            var r = document.getElementById('au-radius').value;
            document.getElementById('au-radius-val').textContent = r;
            preview.style.setProperty('--pv-radius', r + 'px');
            document.documentElement.style.setProperty('--au-radius', r + 'px');
            var font = document.getElementById('au-font').value.trim();
            preview.style.setProperty('--pv-font', font ? "'" + font + "', system-ui, sans-serif" : 'inherit');
            if (font && /^[A-Za-z0-9 ]+$/.test(font)) {
                var id = 'au-font-' + font.replace(/ /g, '-');
                if (!document.getElementById(id)) {
                    var link = document.createElement('link');
                    link.id = id; link.rel = 'stylesheet';
                    link.href = 'https://fonts.googleapis.com/css2?family=' + font.replace(/ /g, '+') + ':wght@400;600;800&display=swap';
                    document.head.appendChild(link);
                }
            }
            document.getElementById('pv-name').textContent = document.getElementById('au-name').value || 'Pterodactyl';
            // Recompilation proposée dès qu'une couleur change
            var changed = colorKeys.some(function (k) { return initial[k] && textInput(k).value.toLowerCase() !== String(initial[k]).toLowerCase(); });
            if (changed && !rebuild.dataset.touched) rebuild.checked = true;
        }

        colorKeys.forEach(function (key) {
            colorInput(key).addEventListener('input', function () { textInput(key).value = this.value; presetInput.value = 'custom'; markPreset(); paint(); });
            textInput(key).addEventListener('input', function () {
                if (hexRe.test(this.value)) colorInput(key).value = this.value;
                presetInput.value = 'custom'; markPreset(); paint();
            });
        });
        ['au-radius', 'au-font', 'au-name'].forEach(function (id) { document.getElementById(id).addEventListener('input', paint); });
        rebuild.addEventListener('change', function () { this.dataset.touched = '1'; });

        // Aperçu du logo choisi avant envoi
        document.getElementById('au-logo-file').addEventListener('change', function () {
            var img = document.getElementById('pv-logo');
            if (this.files && this.files[0]) { img.src = URL.createObjectURL(this.files[0]); img.style.display = ''; }
        });
        document.getElementById('au-logo-url').addEventListener('change', function () {
            var img = document.getElementById('pv-logo');
            if (/^https?:\/\//.test(this.value)) { img.src = this.value; img.style.display = ''; }
        });

        // Presets
        var box = document.getElementById('au-presets');
        function markPreset() {
            Array.prototype.forEach.call(box.children, function (el) { el.classList.toggle('active', el.dataset.name === presetInput.value); });
        }
        presets.forEach(function (p) {
            var b = document.createElement('button');
            b.type = 'button'; b.className = 'au-preset'; b.dataset.name = p.name; b.title = p.description || '';
            var sw = document.createElement('span');
            sw.className = 'au-swatch';
            sw.style.background = 'linear-gradient(90deg,' + p.ACCENT + ',' + p.ACCENT_2 + ')';
            b.appendChild(sw);
            b.appendChild(document.createTextNode(p.name));
            b.addEventListener('click', function () {
                colorKeys.forEach(function (k) { if (hexRe.test(p[k] || '')) { textInput(k).value = p[k]; colorInput(k).value = p[k]; } });
                presetInput.value = p.name; markPreset(); paint();
            });
            box.appendChild(b);
        });
        markPreset();
        paint();
        rebuild.checked = false;

        // Suivi de l'application
        var icon = document.getElementById('au-status-icon');
        var text = document.getElementById('au-status-text');
        var statusBox = document.getElementById('au-status-box');
        function show(s) {
            if (!s || !s.state) return;
            statusBox.style.display = '';
            text.textContent = s.message || s.state;
            icon.className = 'fa fa-fw ' + ({ queued: 'fa-clock-o', running: 'fa-refresh fa-spin', done: 'fa-check text-success', error: 'fa-times text-danger' }[s.state] || 'fa-info');
        }
        var last = @json($status ?? []);
        show(last);
        function poll() {
            fetch(statusUrl, { credentials: 'same-origin', headers: { Accept: 'application/json' } })
                .then(function (r) { return r.json(); })
                .then(function (s) {
                    show(s);
                    if (s.state === 'queued' || s.state === 'running') { setTimeout(poll, 2500); }
                    else if (s.state === 'done' && (last.state === 'queued' || last.state === 'running')) { location.reload(); }
                    last = s;
                })
                .catch(function () { setTimeout(poll, 5000); });
        }
        if (last.state === 'queued' || last.state === 'running') setTimeout(poll, 1500);
    })();
    </script>
@endsection
