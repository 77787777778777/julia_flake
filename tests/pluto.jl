# Runs notebook.jl the way Pluto does: in a process of its own, with the
# packages that Pluto's package manager installs for it.  Needs the network
# the first time, and the GPU.
#
#   guix shell .#default -- julia --project=pluto tests/pluto.jl

import Pluto
using Test

const NOTEBOOK = joinpath(mktempdir(), "notebook.jl")
cp(joinpath(@__DIR__, "notebook.jl"), NOTEBOOK)

session = Pluto.ServerSession()
notebook = Pluto.SessionActions.open(session, NOTEBOOK; run_async = false)

cell(i) = notebook.cells[i]
body(i) = cell(i).output.body

for c in notebook.cells
    c.errored && println(stderr, "failed: ", c.code, "\n", c.output.body)
end

@testset "Pluto" begin
    @testset "every cell runs" begin
        @test !any(c -> c.errored, notebook.cells)
    end
    @testset "CUDA computes" begin
        @test body(3) == "9000.0"
        println("GPU: ", body(4))
    end
    @testset "a plot is drawn" begin
        @test cell(5).output.mime isa Union{MIME"image/svg+xml",MIME"text/html",MIME"image/png"}
        @test length(body(5)) > 1000
    end
    @testset "@bind reruns what depends on it" begin
        notebook.bonds[:n] = Pluto.BondValue(7)
        Pluto.set_bond_values_reactive(; session, notebook,
                                       bound_sym_names = [:n],
                                       run_async = false)
        @test body(3) == "49000.0"
    end
end

Pluto.SessionActions.shutdown(session, notebook; async = false)
