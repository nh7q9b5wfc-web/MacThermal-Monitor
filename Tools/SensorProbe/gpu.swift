import Metal
let src = """
#include <metal_stdlib>
using namespace metal;
kernel void burn(device float *o [[buffer(0)]], uint id [[thread_position_in_grid]]) {
  float x = float(id) * 0.0001;
  for (int i = 0; i < 20000; i++) { x = fma(sin(x), cos(x), 0.5f); }
  o[id] = x;
}
"""
let dev = MTLCreateSystemDefaultDevice()!
let lib = try! dev.makeLibrary(source: src, options: nil)
let p = try! dev.makeComputePipelineState(function: lib.makeFunction(name: "burn")!)
let q = dev.makeCommandQueue()!
let n = 1 << 20
let buf = dev.makeBuffer(length: n * 4)!
let end = Date().addingTimeInterval(Double(CommandLine.arguments[1])!)
while Date() < end {
  let cb = q.makeCommandBuffer()!; let e = cb.makeComputeCommandEncoder()!
  e.setComputePipelineState(p); e.setBuffer(buf, offset: 0, index: 0)
  e.dispatchThreads(MTLSize(width: n, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: 256, height: 1, depth: 1))
  e.endEncoding(); cb.commit(); cb.waitUntilCompleted()
}
print("done", dev.name)
