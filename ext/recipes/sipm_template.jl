# This file is a part of LegendMakie.jl, licensed under the MIT License (MIT).

# Plots of the results of LegendDSP's SiPM template functions (`dsp_sipm_pulse_selection_compressed`,
# `dsp_sipm_template`, `dsp_sipm_noise_spectrum`, `dsp_sipm_kernel`), one `lplot!` method per view,
# dispatching on the field names of a report built from these results. Times are in µs relative
# to the trigger, which is sample `n_pretrigger + 1`.

sipm_template_time(n, n_pretrigger, dt) = ((1:n) .- (n_pretrigger + 1)) .* Unitful.ustrip(u"µs", dt)

# 2D histogram of the columns of `values` over their times `t` with `rebin` samples per time bin; returns the axis
function sipm_template_heatmap!(t, values, ylims, nbins; rebin::Int = 1, kwargs...)
    Δt = step(t)
    edges = (range(first(t) - Δt / 2, step = rebin * Δt, length = cld(length(t), rebin) + 1), range(ylims..., length = nbins + 1))
    fig = LegendMakie.lhist!(repeat(t, size(values, 2)), vec(values); bins = edges, titlealign = :center, colorbarlabel = "Samples", watermark = false, kwargs...)
    # the gap to the colorbar leaves room for the logo and the date
    Makie.colgap!(Makie.content(fig[1, 1]), 40)
    Makie.current_axis()
end

# isolated pulses in ADC, one column of `pulses` per pulse
function LegendMakie.lplot!(
        report::NamedTuple{(:pulses, :n_pretrigger, :dt)};
        ylims = nothing, nbins::Int = 300, title::AbstractString = "", titlesize = 18,
        xlabel = "Time after trigger (µs)", ylabel = "Waveform − baseline (ADC)",
        watermark::Bool = true, final::Bool = !isempty(title), kwargs...
    )
    fig = Makie.current_figure()
    t = sipm_template_time(size(report.pulses, 1), report.n_pretrigger, report.dt)
    # range from the height of 98 % of the pulses: a few large pulses would compress the rest
    height = StatsBase.quantile(vec(maximum(report.pulses, dims = 1)), 0.98)
    ax = sipm_template_heatmap!(t, report.pulses, something(ylims, (-0.15 * height, 1.1 * height)), nbins; title, titlesize, xlabel, ylabel)
    Makie.text!(ax, 0.98, 0.92, text = "$(size(report.pulses, 2)) isolated pulses", space = :relative, align = (:right, :top))
    watermark && LegendMakie.add_watermarks!(; final, kwargs...)
    fig
end

# pulses of the template, each over its trigger amplitude times the template height `peak`, with the template `pulse` on top
function LegendMakie.lplot!(
        report::NamedTuple{(:pulses, :trig_amp, :peak, :pulse, :n_pretrigger, :dt)};
        ylims = (-0.3, 1.6), nbins::Int = 300, title::AbstractString = "", titlesize = 18,
        xlabel = "Time after trigger (µs)", ylabel = "Waveform / pulse height", legend_position = :rt,
        watermark::Bool = true, final::Bool = !isempty(title), kwargs...
    )
    fig = Makie.current_figure()
    t = sipm_template_time(length(report.pulse), report.n_pretrigger, report.dt)
    ax = sipm_template_heatmap!(t, report.pulses ./ (report.peak .* report.trig_amp'), ylims, nbins; title, titlesize, xlabel, ylabel)
    Makie.lines!(ax, t, report.pulse; color = LegendMakie.AchatBlue, linewidth = 2, label = "Template (median of $(size(report.pulses, 2)) pulses)")
    legend_position == :none || Makie.axislegend(ax, position = legend_position, margin = (10, 10, 10, 20), framevisible = true, framecolor = :lightgray, backgroundcolor = :white)
    watermark && LegendMakie.add_watermarks!(; final, kwargs...)
    fig
end

# noise traces in ADC, one column of `traces` per trace
function LegendMakie.lplot!(
        report::NamedTuple{(:traces, :dt)};
        ylims = nothing, nbins::Int = 160, title::AbstractString = "", titlesize = 18,
        xlabel = "Time (µs)", ylabel = "Waveform − baseline (ADC)",
        watermark::Bool = true, final::Bool = !isempty(title), kwargs...
    )
    fig = Makie.current_figure()
    t = (0:(size(report.traces, 1) - 1)) .* Unitful.ustrip(u"µs", report.dt)
    σ = StatsBase.median(StatsBase.std(report.traces, dims = 1))
    ax = sipm_template_heatmap!(t, report.traces, something(ylims, (-8σ, 8σ)), nbins; rebin = 4, title, titlesize, xlabel, ylabel)
    Makie.text!(ax, 0.98, 0.92, text = "$(size(report.traces, 2)) noise traces, σ = $(round(σ, digits = 2)) ADC", space = :relative, align = (:right, :top))
    watermark && LegendMakie.add_watermarks!(; final, kwargs...)
    fig
end

# template on a log scale with the window of the tail fit and the tail that continues it beyond its last sample
function LegendMakie.lplot!(
        report::NamedTuple{(:pulse, :tail_tau, :tail_level, :tail_fit_window, :n_pretrigger, :dt)};
        continuation = 15.0u"µs", title::AbstractString = "", titlesize = 18, titlegap = 2,
        xlabel = "Time after trigger (µs)", ylabel = "Template (pulse height 1)", ylims = (1e-5, 2), legend_position = :rt,
        row::Int = 1, col::Int = 1, watermark::Bool = true, final::Bool = !isempty(title), kwargs...
    )
    fig = Makie.current_figure()
    t = sipm_template_time(length(report.pulse), report.n_pretrigger, report.dt)
    window = Unitful.ustrip.(u"µs", report.tail_fit_window)
    t_end = last(t) + Unitful.ustrip(u"µs", continuation)
    ax = Makie.Axis(fig[row, col]; title, titlesize, titlegap, xlabel, ylabel, yscale = Makie.log10, limits = ((first(t), t_end), ylims))
    Makie.vspan!(ax, first(window), last(window); color = (LegendMakie.CoaxGreen, 0.2), label = "Tail fit window")
    pos = report.pulse .> 0
    Makie.lines!(ax, t[pos], report.pulse[pos]; color = :black, linewidth = 2, label = "Template")
    if !iszero(report.tail_tau)
        τ = Unitful.ustrip(u"µs", report.tail_tau)
        t_tail = range(first(window), t_end, length = 200)
        Makie.lines!(ax, t_tail, report.tail_level .* exp.(-(t_tail .- last(t)) ./ τ); color = :red, linestyle = :dash, linewidth = 2,
            label = "Tail: τ = $(round(τ, digits = 2)) µs")
    end
    legend_position == :none || Makie.axislegend(ax, position = legend_position)
    watermark && LegendMakie.add_watermarks!(; final, kwargs...)
    fig
end

# template, target and template through the kernel; their deviation in the tail window; the scan of the noise weight
function LegendMakie.lplot!(
        report::NamedTuple{(:template, :target, :response, :tail, :scan, :lambda, :tail_max, :n_pretrigger, :dt)};
        title::AbstractString = "", titlesize = 18, titlegap = 0, xlims = nothing, legend_position = :rt,
        row::Int = 1, col::Int = 1, watermark::Bool = true, final::Bool = !isempty(title), kwargs...
    )
    fig = Makie.current_figure()
    t = sipm_template_time(length(report.target), report.n_pretrigger, report.dt)
    t_tail = (first(report.tail), last(report.tail)) .* Unitful.ustrip(u"µs", report.dt)
    xlims = something(xlims, (-1.0, last(t_tail) + 1.0))
    sel = findall(x -> first(xlims) <= x <= last(xlims), t)
    peak = maximum(report.target)
    limit = 100 * report.tail_max
    g = Makie.GridLayout(fig[row, col])

    ax = Makie.Axis(g[1, 1]; ylabel = "Amplitude / peak", limits = (xlims, nothing), xticklabelsvisible = false)
    Makie.vspan!(ax, t_tail...; color = (LegendMakie.CoaxGreen, 0.2), label = "Tail window")
    Makie.lines!(ax, t[sel], report.template[sel] ./ maximum(report.template); color = LegendMakie.DiamondGrey, linewidth = 4, label = "Template")
    Makie.lines!(ax, t[sel], report.response[sel] ./ peak; color = :black, linewidth = 2, label = "Template through the kernel")
    Makie.lines!(ax, t[sel], report.target[sel] ./ peak; color = :red, linestyle = :dash, linewidth = 2, label = "Target")
    legend_position == :none || Makie.axislegend(ax, position = legend_position)

    axd = Makie.Axis(g[2, 1]; xlabel = "Time after trigger (µs)", ylabel = "Deviation (%)", limits = (xlims, (-4 * limit, 4 * limit)))
    Makie.vspan!(axd, t_tail...; color = (LegendMakie.CoaxGreen, 0.2))
    Makie.hlines!(axd, [-limit, limit]; color = :gray, linestyle = :dash, linewidth = 2, label = "Limit $limit %")
    Makie.lines!(axd, t[sel], 100 .* (report.response[sel] .- report.target[sel]) ./ peak; color = :black, linewidth = 2, label = "Kernel output − target")
    legend_position == :none || Makie.axislegend(axd, position = legend_position)
    Makie.linkxaxes!(ax, axd)

    axs = Makie.Axis(g[3, 1]; xlabel = "Noise weight λ", ylabel = "Tail (%)", xscale = Makie.log10, yscale = Makie.log10,
        limits = (extrema(report.scan.λ), (limit / 100, limit * 100)))
    Makie.lines!(axs, report.scan.λ, max.(100 .* report.scan.tail_deviation, limit / 1000); color = :black, linewidth = 2, label = "Largest deviation")
    Makie.lines!(axs, report.scan.λ, max.(100 .* report.scan.tail_sum, limit / 1000); color = LegendMakie.PPCPurple, linewidth = 2, label = "Largest running sum")
    Makie.hlines!(axs, [limit]; color = :gray, linestyle = :dash, linewidth = 2)
    Makie.vlines!(axs, [report.lambda]; color = :red, linewidth = 2, label = "λ = $(round(report.lambda, sigdigits = 2))")
    legend_position == :none || Makie.axislegend(axs, position = :lt)

    # a row of its own: the top tick label of the first axis reaches above the axes
    !isempty(title) && Makie.Label(g[0, :], title, padding = (0, 0, titlegap, 0), fontsize = titlesize, font = :bold)
    Makie.current_axis!(ax)
    watermark && LegendMakie.add_watermarks!(; final, kwargs...)
    fig
end

# power of template, target and weighted noise per frequency, and the gain of the kernel against the plain inverse
function LegendMakie.lplot!(
        report::NamedTuple{(:freq, :template, :target, :noise, :gain, :lambda)};
        title::AbstractString = "", titlesize = 18, titlegap = 0, legend_position = :lb,
        row::Int = 1, col::Int = 1, watermark::Bool = true, final::Bool = !isempty(title), kwargs...
    )
    fig = Makie.current_figure()
    f = Unitful.ustrip.(u"MHz", report.freq)
    k = 2:length(f)
    inverse = sqrt.(report.target[k] ./ report.template[k])
    g = Makie.GridLayout(fig[row, col])

    ax = Makie.Axis(g[1, 1]; ylabel = "Power (a.u.)", xscale = Makie.log10, yscale = Makie.log10, xticklabelsvisible = false,
        limits = ((f[2], f[end]), (maximum(report.template[k]) * 1e-9, maximum(report.template[k]) * 5)))
    Makie.lines!(ax, f[k], report.template[k]; color = :black, linewidth = 2, label = "Template |P|²")
    Makie.lines!(ax, f[k], report.target[k]; color = LegendMakie.PPCPurple, linewidth = 2, label = "Target |G|²")
    Makie.lines!(ax, f[k], report.lambda .* report.noise[k]; color = :gray, linewidth = 2, label = "Noise λN, λ = $(round(report.lambda, sigdigits = 2))")
    legend_position == :none || Makie.axislegend(ax, position = legend_position)

    axg = Makie.Axis(g[2, 1]; xlabel = "Frequency (MHz)", ylabel = "Gain", xscale = Makie.log10, yscale = Makie.log10,
        limits = ((f[2], f[end]), (maximum(inverse) * 1e-4, maximum(inverse) * 3)))
    Makie.lines!(axg, f[k], inverse; color = :gray, linewidth = 2, label = "Plain inverse |G / P|")
    Makie.lines!(axg, f[k], report.gain[k]; color = :red, linewidth = 2, label = "Kernel |H|")
    legend_position == :none || Makie.axislegend(axg, position = legend_position)
    Makie.linkxaxes!(ax, axg)

    !isempty(title) && Makie.Label(g[0, :], title, padding = (0, 0, titlegap, 0), fontsize = titlesize, font = :bold)
    Makie.current_axis!(ax)
    watermark && LegendMakie.add_watermarks!(; final, kwargs...)
    fig
end

# kernel coefficients over the lag: the whole kernel and `zoom` around lag 0
function LegendMakie.lplot!(
        report::NamedTuple{(:coeffs, :n_samples, :dt)};
        zoom = 1.0u"µs", title::AbstractString = "", titlesize = 18, titlegap = 0, legend_position = :rt,
        row::Int = 1, col::Int = 1, watermark::Bool = true, final::Bool = !isempty(title), kwargs...
    )
    fig = Makie.current_figure()
    n_half = (report.n_samples - 1) ÷ 2
    lag = (-n_half:n_half) .* Unitful.ustrip(u"µs", report.dt)
    z = Unitful.ustrip(u"µs", zoom)
    sel = findall(x -> -z <= x <= z, lag)
    g = Makie.GridLayout(fig[row, col])

    ax = Makie.Axis(g[1, 1]; ylabel = "Coefficient")
    Makie.lines!(ax, lag, report.coeffs; color = :black, linewidth = 2, label = "$(report.n_samples) coefficients, ±$(round(last(lag), digits = 1)) µs")
    legend_position == :none || Makie.axislegend(ax, position = legend_position)

    axz = Makie.Axis(g[2, 1]; xlabel = "Lag (µs)", ylabel = "Coefficient", limits = ((-z, z), nothing))
    Makie.lines!(axz, lag[sel], report.coeffs[sel]; color = :black, linewidth = 2, label = "±$z µs around lag 0")
    legend_position == :none || Makie.axislegend(axz, position = legend_position)

    !isempty(title) && Makie.Label(g[0, :], title, padding = (0, 0, titlegap, 0), fontsize = titlesize, font = :bold)
    Makie.current_axis!(ax)
    watermark && LegendMakie.add_watermarks!(; final, kwargs...)
    fig
end
