//! On-device export for verified, local Phonon language packs. Derived from
//! Gradium's ptts/examples/export_coreml.rs (0.8.5, MIT OR Apache-2.0).
//! No hub, arbitrary model paths, CLI options or speech-to-speech inputs.
use anyhow::{Context, Result};
use ptts_coreml::Weights;
use ptts_coreml::mil::Gelu;
use ptts_coreml::package::write_mlpackage_with_weights;
use ptts_coreml::phonon::{flow_lm as fl, mimi};
use safetensors::tensor::{Dtype, TensorView};
use std::collections::HashMap;
use std::path::Path;

fn write(out: &Path, name: &str, built: fl::Built) -> Result<()> {
    let (model, blob) = built;
    write_mlpackage_with_weights(&out.join(format!("{name}.mlpackage")), &model, blob)
        .with_context(|| format!("writing {name}"))
}

pub fn export(raw: &Path, out: &Path) -> Result<()> {
    let ck = ptts::checkpoint::Checkpoint::open(raw)?;
    let max_tokens = ptts::plan::MAX_FIT_TOKENS;
    let cfg = &ck.config;
    anyhow::ensure!(cfg.voices.is_empty() && ck.voices.len() > 1, "expected external voices");
    anyhow::ensure!(ck.weights == raw.join("model.safetensors"), "expected local safetensors");
    let f = &cfg.flow_lm;
    let dims = fl::Dims {
        d: f.d_model,
        heads: f.num_heads,
        attn: f.attn_dim.unwrap_or(f.d_model),
        kv_heads: f.num_kv_heads.unwrap_or(f.num_heads),
        layers: f.num_layers,
        ff: f.dim_feedforward,
        ldim: f.ldim,
        z: f.z_dim,
        flow_d: f.flow_dim,
        flow_blocks: f.flow_depth,
    };
    anyhow::ensure!(
        dims.heads > 0
            && dims.attn.is_multiple_of(dims.heads)
            && dims.kv_heads > 0
            && dims.heads.is_multiple_of(dims.kv_heads),
        "the config's attention heads do not divide its width or its key/value heads"
    );
    let flow = match f.flow_type {
        ptts::flow_lm::FlowType::Lsd => fl::FlowType::Lsd,
        ptts::flow_lm::FlowType::Drifting => fl::FlowType::Drifting,
        ptts::flow_lm::FlowType::Pointwise => fl::FlowType::Pointwise,
    };
    anyhow::ensure!(
        flow != fl::FlowType::Lsd || cfg.lsd_decode_steps == 1,
        "the Core ML graph takes one flow step; this checkpoint wants {}",
        cfg.lsd_decode_steps
    );
    let time_norm = match f.time_rms_norm {
        ptts::flow_lm::TimeRmsNorm::Rms => fl::TimeNorm::Rms,
        ptts::flow_lm::TimeRmsNorm::RmsVar => fl::TimeNorm::RmsVar,
    };
    // The FFN activation each transformer was trained with, as ptts picks it.
    let gelu = |g: Option<ptts::transformer::Gelu>| match g.unwrap_or_else(|| cfg.default_gelu()) {
        ptts::transformer::Gelu::Erf => Gelu::Erf,
        ptts::transformer::Gelu::Tanh => Gelu::Tanh,
    };
    let m = &cfg.mimi;
    let hop: usize = m.ratios.iter().product();
    let mimi_dims = mimi::Dims {
        ldim: m.quantizer_dimension,
        dim: m.dimension,
        d_model: m.transformer_d_model,
        heads: m.transformer_num_heads,
        layers: m.transformer_num_layers,
        ff: m.transformer_dim_feedforward,
        out_dim: m.decoder_dimension.unwrap_or(m.dimension),
        n_filters: m.n_filters,
        ratios: m.ratios.clone(),
        kernel_size: m.kernel_size,
        residual_kernel_size: m.residual_kernel_size,
        last_kernel_size: m.last_kernel_size,
        compress: m.compress,
        steps: (m.sample_rate as f64 / hop as f64 / m.frame_rate).round() as usize,
    };
    anyhow::ensure!(
        m.channels == 1
            && m.n_residual_layers == 1
            && mimi_dims.steps > 1
            && (m.quantizer_dimension, m.quantizer_output_dimension) == (f.ldim, m.dimension),
        "the Core ML Mimi graph takes a mono decoder with one residual block per stage that \
         upsamples the flow LM's latents"
    );
    let window = m.transformer_context;

    // Tensor names as ptts reads them, whichever naming the checkpoint uses.
    let wt = Weights::open(&ck.weights)
        .map_err(anyhow::Error::msg)?
        .renamed(ptts::loader::remap_key);
    // The same weights through ptts's loader, for what the runtime computes from them rather
    // than what the graphs hold: voice embeddings and the conditioning.
    let vb = ptts::loader::load_weights::<xn::Unquantized<f32, xn::CpuDevice>>(
        &ck.weights,
        &xn::CpuDevice,
    )?;
    // Voices may hold speaker-Mimi latents rather than ready-to-use embeddings, projected with
    // the same checkpoint weight the Rust runtime uses when adding a voice.
    let speaker_proj = ptts::loader::load_speaker_proj(&vb, cfg)?;
    let embeddings_ext = cfg.embeddings_ext.as_deref();

    // What the flow LM adds to every frame's input, `D` wide: the checkpoint's conditioners
    // summed, at the values given and their defaults for the rest. Zeros without any.
    let given = HashMap::new();
    let conditions = |values: &HashMap<String, String>| -> Result<Vec<f32>> {
        Ok(match ptts::loader::load_conditions::<f32, _>(&vb, cfg, values)? {
            Some(sum) => sum.to_vec()?,
            None => vec![0f32; dims.d],
        })
    };

    std::fs::create_dir_all(out.join("voices"))?;
    let mut vlen = 0;
    for (name, path) in &ck.voices {
        let emb = ptts::loader::load_voice_emb(
            path, embeddings_ext, speaker_proj.as_ref(), &xn::CpuDevice,
        ).with_context(|| format!("voice {name}"))?;
        let shape = emb.dims().to_vec();
        anyhow::ensure!(shape.len() == 3 && shape[2] == dims.d, "invalid voice dimensions");
        vlen = vlen.max(shape[1]);
        let bytes: Vec<u8> = emb.to_vec()?.iter().flat_map(|v| v.to_le_bytes()).collect();
        let view = TensorView::new(Dtype::F32, shape, &bytes)?;
        safetensors::serialize_to_file([("emb", view)], None, &out.join(format!("voices/{name}.safetensors")))?;
    }
    let max_frames = ptts::plan::frame_budget(max_tokens, m.frame_rate);
    let ctx = vlen + max_tokens + max_frames + 16;
    let flow_lm = fl::build(&wt, &dims, ctx, max_tokens, time_norm, gelu(f.gelu), flow)
        .map_err(anyhow::Error::msg)?;
    write(out, &fl::package_name(ctx), flow_lm)?;
    let decoder = mimi::build(&wt, &mimi_dims, mimi_dims.cache_len(window), gelu(m.gelu))
        .map_err(anyhow::Error::msg)?;
    write(out, &mimi_dims.package_name(window), decoder)?;
    let get = |n: &str| wt.get(n).map_err(anyhow::Error::msg);
    let mut host: Vec<(&str, Vec<usize>, Vec<u8>)> = Vec::new();
    // The text table at the model's width: a low-rank one through its `output_proj`, as ptts
    // projects it at load.
    {
        let (shape, table) = get("flow_lm.conditioner.embed.weight")?;
        let (shape, table) = match wt.get("flow_lm.conditioner.output_proj.weight") {
            Ok((proj_shape, proj)) => {
                let (rows, rank, d) = (shape[0], shape[1], proj_shape[0]);
                let mut out = vec![0f32; rows * d];
                for (row, o) in table.chunks(rank).zip(out.chunks_mut(d)) {
                    for (v, p) in o.iter_mut().zip(proj.chunks(rank)) {
                        *v = row.iter().zip(p).map(|(a, b)| a * b).sum();
                    }
                }
                (vec![rows, d], out)
            }
            Err(_) => (shape.to_vec(), table.to_vec()),
        };
        host.push((
            "flow_lm.conditioner.embed.weight",
            shape,
            table.iter().flat_map(|v| v.to_le_bytes()).collect(),
        ));
    }
    for n in ["flow_lm.input_linear.weight", "flow_lm.bos_emb"] {
        let (shape, data) = get(n)?;
        host.push((n, shape.to_vec(), data.iter().flat_map(|v| v.to_le_bytes()).collect()));
    }
    host.push((
        "flow_lm.conditions",
        vec![dims.d],
        conditions(&given)?.iter().flat_map(|v| v.to_le_bytes()).collect(),
    ));
    let views: HashMap<&str, TensorView> = host
        .iter()
        .map(|(n, s, b)| Ok((*n, TensorView::new(Dtype::F32, s.clone(), b)?)))
        .collect::<Result<_>>()?;
    safetensors::serialize_to_file(&views, None, &out.join("host.safetensors"))?;

    std::fs::copy(raw.join("tokenizer.json"), out.join("tokenizer.json"))?;
    let meta = serde_json::json!({
        "ctx": ctx,
        "prefill_len": max_tokens,
        "max_frames": max_frames,
        "mimi": mimi_dims.to_json(),
        "mimi_window": window,
        "eos_threshold": cfg.eos_threshold,
        "temperature": 0.3,
        "dims": {
            "d": dims.d, "heads": dims.heads, "attn": dims.attn, "kv_heads": dims.kv_heads,
            "layers": dims.layers, "ff": dims.ff, "ldim": dims.ldim, "z": dims.z,
            "flow_d": dims.flow_d, "flow_blocks": dims.flow_blocks,
        },
        "languages": cfg.languages,
    });
    std::fs::write(out.join("bundle.json"), serde_json::to_vec(&meta)?)?;
    Ok(())
}

/// Local checkpoint and a new, app-owned staging directory, both UTF-8.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn ptts_prepare_local(raw: *const std::ffi::c_char, out: *const std::ffi::c_char) -> bool {
    crate::guarded(|| {
        let raw = unsafe { std::ffi::CStr::from_ptr(raw) }.to_str().map_err(|e| e.to_string())?;
        let out = unsafe { std::ffi::CStr::from_ptr(out) }.to_str().map_err(|e| e.to_string())?;
        export(Path::new(raw), Path::new(out)).map_err(|e| e.to_string())
    }).is_ok()
}
