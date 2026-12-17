# A very small command line parser, so that the scripts do not need extra packages.
#
# Usage:
#   spec = [
#       Option("pez-direction", "SW", "direction of the PEZ relative to the cluster"),
#       Option("mc-samples", 1000, "number of Monte Carlo samples"),
#       Flag("no-bias-correction", "skip the Elia-based bias correction"),
#   ]
#   args = parse_cli(spec, ARGS; description="...")
#   args["pez-direction"], args["mc-samples"], args["no-bias-correction"]
#
# Option values are converted to the type of their default (String, Int, Float64, or a
# Vector of those for options that take several values, e.g. `--years 2016 2024`).

struct Option
    name::String
    default::Any
    help::String
end

struct Flag
    name::String
    help::String
end

function _convert(T, s::AbstractString, name)
    T <: AbstractString && return String(s)
    v = tryparse(T, s)
    v === nothing && error("--$name: cannot interpret '$s' as $(T)")
    return v
end

function print_help(spec, description, io=stdout)
    println(io, description)
    println(io, "\nOptions:")
    for s in spec
        if s isa Flag
            println(io, "  --", rpad(s.name, 26), s.help)
        else
            d = s.default isa AbstractVector ? join(s.default, " ") : string(s.default)
            println(io, "  --", rpad(s.name * " <value>", 26), s.help, " (default: ", d, ")")
        end
    end
    println(io, "  --", rpad("help", 26), "show this message")
end

function parse_cli(spec, argv=ARGS; description="")
    out = Dict{String,Any}()
    byname = Dict{String,Any}()
    for s in spec
        byname[s.name] = s
        out[s.name] = s isa Flag ? false : s.default
    end
    i = 1
    while i <= length(argv)
        a = argv[i]
        if a in ("-h", "--help")
            print_help(spec, description)
            exit(0)
        end
        startswith(a, "--") || error("unexpected argument '$a' (see --help)")
        name, inline = occursin('=', a) ? split(a[3:end], '='; limit=2) : (a[3:end], nothing)
        haskey(byname, name) || error("unknown option --$name (see --help)")
        s = byname[name]
        if s isa Flag
            out[name] = true
            i += 1
        elseif s.default isa AbstractVector
            T = eltype(s.default)
            vals = T[]
            inline !== nothing && push!(vals, _convert(T, inline, name))
            i += 1
            while i <= length(argv) && !startswith(argv[i], "--")
                push!(vals, _convert(T, argv[i], name))
                i += 1
            end
            out[name] = vals
        else
            val = inline !== nothing ? inline : (i < length(argv) ? argv[i+1] : error("--$name needs a value"))
            out[name] = _convert(typeof(s.default), val, name)
            i += inline !== nothing ? 1 : 2
        end
    end
    return out
end
