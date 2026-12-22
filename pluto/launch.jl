# What the `pluto' command runs: install the pinned Pluto on first use, then
# start the server.

const USAGE = """
usage: pluto [OPTION...] [NOTEBOOK.jl]

  --port=PORT     listen on PORT (default: the first free one from 1234)
  --host=ADDRESS  listen on ADDRESS (default: 127.0.0.1)
  --no-browser    print the address instead of opening it
  -h, --help      show this help
"""

function parse_arguments(arguments)
    options = Dict{Symbol,Any}()
    for argument in arguments
        if argument in ("-h", "--help")
            print(USAGE)
            exit(0)
        elseif argument == "--no-browser"
            options[:launch_browser] = false
        elseif startswith(argument, "--port=")
            port = tryparse(Int, chopprefix(argument, "--port="))
            port === nothing && fail("not a port: $argument")
            options[:port] = port
        elseif startswith(argument, "--host=")
            options[:host] = String(chopprefix(argument, "--host="))
        elseif startswith(argument, "-")
            fail("unknown option: $argument")
        elseif haskey(options, :notebook)
            fail("more than one notebook")
        elseif !isfile(argument)
            fail("no such notebook: $argument")
        else
            options[:notebook] = abspath(argument)
        end
    end
    options
end

function fail(message)
    println(stderr, "pluto: ", message, "\n\n", USAGE)
    exit(64)
end

const OPTIONS = parse_arguments(ARGS)

import Pkg
# Quick when everything is there already.
Pkg.instantiate()

import Pluto

# Ctrl-C may reach Pluto while it starts, or in one of its background tasks.
interrupted(e) = e isa InterruptException
interrupted(e::TaskFailedException) = interrupted(e.task.exception)

# Let Pluto see Ctrl-C, so that it shuts its notebooks down.
Base.exit_on_sigint(false)
try
    Pluto.run(; OPTIONS...)
catch e
    interrupted(e) || rethrow()
end
