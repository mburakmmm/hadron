//! `hadron-cranelift-ref <triple> <in.clif> <in.manifest> <out.o>`: compiles CLIF functions whose
//! external names are `u0:N` (function N) / `u1:N` (data N) into a relocatable object, with
//! `opt_level=speed`, PIC, the verifier enabled and the ISA's baseline features. The manifest,
//! written by Hadron's `bench-reference` exporter, lists symbols in index order:
//!   func <name> <export|local>
//!   data <name> <export|local> <ro|rw> <align> <hex bytes or ->
//!   reloc <data index> <offset> <func|data> <target index>
use cranelift_codegen::settings::{self, Configurable};
use cranelift_codegen::Context;
use cranelift_module::{default_libcall_names, DataDescription, DataId, FuncId, Linkage, Module};
use cranelift_object::{ObjectBuilder, ObjectModule};
use std::process::ExitCode;

fn fail(msg: String) -> ExitCode {
    eprintln!("hadron-cranelift-ref: {msg}");
    ExitCode::from(1)
}

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().collect();
    if args.len() != 5 {
        return fail("usage: hadron-cranelift-ref <triple> <in.clif> <in.manifest> <out.o>".into());
    }
    match run(&args[1], &args[2], &args[3], &args[4]) {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => fail(e),
    }
}

fn linkage(s: &str) -> Result<Linkage, String> {
    match s {
        "export" => Ok(Linkage::Export),
        "local" => Ok(Linkage::Local),
        _ => Err(format!("bad linkage {s}")),
    }
}

fn run(triple: &str, clif_path: &str, manifest_path: &str, out_path: &str) -> Result<(), String> {
    let clif = std::fs::read_to_string(clif_path).map_err(|e| format!("{clif_path}: {e}"))?;
    let manifest = std::fs::read_to_string(manifest_path).map_err(|e| format!("{manifest_path}: {e}"))?;
    let mut fb = settings::builder();
    fb.set("opt_level", "speed").map_err(|e| e.to_string())?;
    fb.set("is_pic", "true").map_err(|e| e.to_string())?;
    fb.set("enable_verifier", "true").map_err(|e| e.to_string())?;
    let isa = cranelift_codegen::isa::lookup_by_name(triple)
        .map_err(|e| format!("{triple}: {e}"))?
        .finish(settings::Flags::new(fb))
        .map_err(|e| e.to_string())?;
    let builder = ObjectBuilder::new(isa, "runtime_suite", default_libcall_names()).map_err(|e| e.to_string())?;
    let mut module = ObjectModule::new(builder);
    let funcs = cranelift_reader::parse_functions(&clif).map_err(|e| format!("CLIF parse: {e}"))?;

    struct Data {
        id: DataId,
        bytes: Option<Vec<u8>>,
        size: usize,
        align: u64,
        relocs: Vec<(u32, bool, usize)>,
    }
    let mut func_ids: Vec<FuncId> = Vec::new();
    let mut datas: Vec<Data> = Vec::new();
    for line in manifest.lines().filter(|l| !l.trim().is_empty()) {
        let f: Vec<&str> = line.split_whitespace().collect();
        match f[0] {
            "func" => {
                let idx = func_ids.len();
                let func = funcs.get(idx).ok_or(format!("manifest function {idx} missing from CLIF"))?;
                let id = module.declare_function(f[1], linkage(f[2])?, &func.signature).map_err(|e| e.to_string())?;
                if id.as_u32() as usize != idx {
                    return Err("function ids out of order".into());
                }
                func_ids.push(id);
            }
            "data" => {
                let id = module.declare_data(f[1], linkage(f[2])?, f[3] == "rw", false).map_err(|e| e.to_string())?;
                if id.as_u32() as usize != datas.len() {
                    return Err("data ids out of order".into());
                }
                let align: u64 = f[4].parse().map_err(|_| "bad align")?;
                let size: usize = f[5].parse().map_err(|_| "bad size")?;
                let bytes = if f[6] == "-" {
                    None
                } else {
                    let h = f[6].as_bytes();
                    let mut v = Vec::with_capacity(h.len() / 2);
                    for i in (0..h.len()).step_by(2) {
                        let s = std::str::from_utf8(&h[i..i + 2]).map_err(|_| "bad hex")?;
                        v.push(u8::from_str_radix(s, 16).map_err(|_| "bad hex")?);
                    }
                    Some(v)
                };
                datas.push(Data { id, bytes, size, align, relocs: Vec::new() });
            }
            "reloc" => {
                let di: usize = f[1].parse().map_err(|_| "bad reloc")?;
                let off: u32 = f[2].parse().map_err(|_| "bad reloc")?;
                let ti: usize = f[4].parse().map_err(|_| "bad reloc")?;
                datas.get_mut(di).ok_or("reloc data index")?.relocs.push((off, f[3] == "func", ti));
            }
            other => return Err(format!("bad manifest line kind {other}")),
        }
    }
    if func_ids.len() != funcs.len() {
        return Err(format!("CLIF has {} functions, manifest {}", funcs.len(), func_ids.len()));
    }
    for d in &datas {
        let mut desc = DataDescription::new();
        match &d.bytes {
            Some(b) => desc.define(b.clone().into_boxed_slice()),
            None => desc.define_zeroinit(d.size),
        }
        desc.set_align(d.align);
        for &(off, is_func, ti) in &d.relocs {
            if is_func {
                let r = module.declare_func_in_data(func_ids[ti], &mut desc);
                desc.write_function_addr(off, r);
            } else {
                let r = module.declare_data_in_data(datas[ti].id, &mut desc);
                desc.write_data_addr(off, r, 0);
            }
        }
        module.define_data(d.id, &desc).map_err(|e| e.to_string())?;
    }
    for (i, func) in funcs.into_iter().enumerate() {
        let mut ctx = Context::for_function(func);
        module
            .define_function(func_ids[i], &mut ctx)
            .map_err(|e| format!("function {i}: {e:?}"))?;
    }
    let bytes = module.finish().emit().map_err(|e| e.to_string())?;
    std::fs::write(out_path, bytes).map_err(|e| format!("{out_path}: {e}"))?;
    Ok(())
}
