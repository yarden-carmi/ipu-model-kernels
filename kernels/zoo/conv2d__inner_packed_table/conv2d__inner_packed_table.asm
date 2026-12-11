{% set ib = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set dw = cin == groups == cout %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.ds_pair ~ '.L' %}
{% set samples = 8 if dw and in0_d3 > 7 else 16 if in0_d3 > 7 else 32 %}

{% macro dot_lane(prefetch, advance=false, branch='') %}
    {% for digit in range(3) %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1
        {% if not loop.last or prefetch %}; LD.MULT.CYCLIC LR11 {{cr.weights}} LR0{% endif %}
        {% if loop.first and advance %}; INC LR13 1{% endif %}
        {% if loop.last and branch %}; BLT.S LR13 LR14 {{branch}}{% endif %} ;;
    {% endfor %}
{% endmacro %}

{% macro dense(n, tag) %}
    SET LR13 CR0 ; SET LR14 CR0 ; LD.MULT R0 LR12 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR11 {{cr.weights}} LR0{% if n > 2 %} ; INC LR14 {{n-2}}{% endif %} ;;
    {% if n <= 4 %}
    {% for c in range(n) %}
    {% if c %}INC LR13 1 ;;{% endif %}
    {{dot_lane(not loop.last)}}
    {% endfor %}
    {% else %}
    DEC LR13 1 ;;
dot_{{tag}}:
    {{dot_lane(true, true, 'dot_' ~ tag)}}
    {{dot_lane(false, true)}}
    {% endif %}
{% endmacro %}

{% macro tap(tag, advance=false) %}
    {% if dw %}
    {% if in0_d3 == 14 and in0_d2 == 14 and stride == 1 %}
    {# Locate the packed source row and lane for this spatial tap. #}
    SET LR8 LR9 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    INC LR15 9 ;;
div_{{tag}}:
    BLT.S LR8 LR15 rem_{{tag}} ;;
    SUB LR8 LR8 LR15 ; INC LR13 1 ; B div_{{tag}} ;;
rem_{{tag}}:
    SET LR15 LR8 ; ADD LR8 LR8 LR8 ;;
    ADD LR15 LR15 LR15 ;;
    ADD LR15 LR15 LR15 ;;
    ADD LR8 LR8 LR15 ; ADD LR15 LR15 LR15 ;;
    ADD LR8 LR8 LR15 ;;
    ADD LR15 LR8 LR10 ;;
    {# LR15 is the source lane; LR8 is the row for channel zero. #}
    SET LR8 LR5 ;;
    {% for bit in range(8) %}ADD LR8 LR8 LR8 ;;{% endfor %}
    ADD LR8 LR8 LR13 ; SET LR12 CR0 ; SET LR11 LR7 ;;
    SET LR14 CR0 ;;
    {% if ob > 1 %}
    SET LR13 CR0 ;; INC LR13 {{ob - 1}} ;;
    BGE.S LR5 LR13 dw_tail_{{tag}} ;;
    INC LR14 127 ; B dw_limit_{{tag}} ;;
dw_tail_{{tag}}:
    {% endif %}
    INC LR14 {{(cout - 1) % 128}} ;;
    {% if ob > 1 %}dw_limit_{{tag}}: SET LR12 LR12 ;;{% endif %}
dw_channel_{{tag}}:
    LD.MULT R0 LR8 {{cr.in0}} ; SET LR13 LR12 ;;
    LD.MULT.CYCLIC LR11 {{cr.weights}} LR0 ;;
    {% for digit in range(3) %}
    MULT.RC.VE LR0 LR15 0 LR0 {{ds}} {{q}} ; AGG.SUM LR13 {{ds}} ; INC LR11 1
    {% if not loop.last %}; LD.MULT.CYCLIC LR11 {{cr.weights}} LR0{% else %}; INC LR8 2 ; INC LR12 1 ; BLT.S LR12 LR14 dw_channel_{{tag}}{% endif %} ;;
    {% endfor %}
    {% if advance %}ADD LR7 LR7 {{cr.tapstep}} ; INC LR10 1 ;;{% endif %}
    {% else %}
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ; SET LR11 LR7 ;;
    LD.MULT R0 LR11 {{cr.weights}} ;;
    {% for digit in range(3) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD
        {% if not loop.last %}; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}{% endif %}
        {% if loop.last and advance %}; ADD LR7 LR7 {{cr.tapstep}} ; INC LR8 {{ib}} ; INC LR10 1{% endif %} ;;
    {% endfor %}
    {% endif %}
    {% else %}
    {% if in0_d2 <= 128 // in0_d3 %}
    {# Each channel occupies one packed spatial row.  Select the tap's
       spatial lane and walk channel rows rather than channel lanes. #}
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR15 LR9 ;;
    SET LR11 LR7 ;;
    {% for bit in range(8) %}
    {% if (in0_d3 // (2 ** bit)) % 2 %}ADD LR13 LR13 LR15 ;;{% endif %}
    {% if 2 ** (bit + 1) <= in0_d3 %}ADD LR15 LR15 LR15 ;;{% endif %}
    {% endfor %}
    ADD LR13 LR13 LR10 ; SET LR14 CR0 ;;
    {% for i in range(cin // 255) %}INC LR14 255 ;;{% endfor %}
    {% if cin % 255 %}INC LR14 {{cin % 255}} ;;{% endif %}
spatial_channels_{{tag}}:
    LD.MULT R0 LR12 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR11 {{cr.weights}} LR0 ;;
    {% for digit in range(3) %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1
       {% if not loop.last %}; LD.MULT.CYCLIC LR11 {{cr.weights}} LR0{% else %}; INC LR12 1{% endif %} ;;
    {% endfor %}
    BLT.S LR12 LR14 spatial_channels_{{tag}} ;;
    {% else %}
    SET LR12 LR8 ; SET LR11 LR7 ;;
    {% if cin >= 128 %}
    SET LR15 LR8 ;;
    {% if cin >= 256 %}INC LR15 {{cin // 128 - 1}} ;;{% endif %}
chunk_{{tag}}:
    {{dense(128, tag ~ '_full')}}
    INC LR12 1 ; BLT.S LR12 LR15 chunk_{{tag}} ;;
    {% endif %}
    {% if cin % 128 %}{{dense(cin % 128, tag ~ '_tail')}}{% endif %}
    {% endif %}
    {% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR15 CR0 ;;
    SUB LR4 LR4 {{cr.origin}} ; DEC LR15 1 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;{% endfor %}
row:
    SET LR3 CR0 ;;
pixel:
    SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR6 4 ;;
block:
    SET LR7 LR6 ; LD.MULT R0 LR6 {{cr.weights}} ;;
    {% for digit in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
        ; INC LR7 1{% if not loop.last %} ; LD.MULT R0 LR7 {{cr.weights}}{% elif dw %} ; ADD LR8 LR4 LR5 ; SET LR9 LR2{% endif %} ;;
    {% endfor %}
    {% if not dw %}SET LR8 LR4 ; SET LR9 LR2 ;;{% endif %}
    {% if dw and kh == 3 and kw == 3 and padding == 1 and stride == 1 %}
    BLE.S LR2 CR0 slow_window ;;
    BLE.S LR3 CR0 slow_window ;;
    SET LR15 {{cr.idims}}.L ;;
    DEC LR15 1 ;;
    BGE.S LR2 LR15 slow_window ;;
    SET LR15 {{cr.idims}}.H ;;
    DEC LR15 1 ;;
    BGE.S LR3 LR15 slow_window ;;
    {% for y in range(3) %}
    {% for x in range(3) %}
    {{tap('fast_' ~ y ~ '_' ~ x, true)}}
    {% endfor %}
    {% if not loop.last %}ADD LR8 LR8 {{cr.rowsteps}}.L ;;{% endif %}
    {% endfor %}
    B window_done ;;
slow_window:
    {% endif %}
    {% if padding %}DEC LR9 {{padding}} ;;{% endif %}
ky:
    SET LR10 LR3 ;;
    {% if padding %}DEC LR10 {{padding}} ; BLT.S LR9 CR0 skip_ky ;;{% endif %}
    BGE.S LR9 {{cr.idims}}.L skip_ky ;;
    {% for x in range(kw) %}
    {% if x < padding %}BLT.S LR10 CR0 skip_{{x}} ;;{% endif %}
    BGE.S LR10 {{cr.idims}}.H skip_{{x}} ;;
    {{tap(x, dw)}}
    {% if dw %}B next_{{x}} ;;{% endif %}
skip_{{x}}:
    ADD LR7 LR7 {{cr.tapstep}}{% if not (not dw and in0_d2 <= 128 // in0_d3) %} ; INC LR8 {{ib}}{% endif %} ; INC LR10 1 ;;
    {% if dw %}next_{{x}}:{% endif %}
    {% endfor %}
    B next_ky ;;
skip_ky:
    {% for x in range(kw) %}ADD LR7 LR7 {{cr.tapstep}}{% if not loop.first %} ; INC LR8 {{ib}}{% endif %} ;;{% endfor %}
    INC LR8 {{ib}} ;;
next_ky:
    SET LR15 LR2 ; INC LR9 1 ; ADD LR8 LR8 {{cr.rowsteps}}.L ;;
    {% if kh - padding - 1 > 0 %}INC LR15 {{kh - padding - 1}} ;;{% elif kh - padding - 1 < 0 %}DEC LR15 {{padding + 1 - kh}} ;;{% endif %}
    {% if kh > 1 %}BLE.S LR9 LR15 ky ;;{% endif %}
    {% if dw and kh == 3 and kw == 3 and padding == 1 and stride == 1 %}window_done:{% endif %}

    # Average sub-bin samples of the activation table, not the preactivations.
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    INC LR14 {{samples - 2}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; LD.MULT R0 LR11 {{cr.weights}} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}
        ; ACTIVATE.QUANTIZE generic {{ds}} {{q}} {{cr.samples}} LR10 ;;
sample:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1
        ; ACTIVATE.QUANTIZE generic {{ds}} {{q}} {{cr.samples}} LR10 ; BLT.S LR10 LR14 sample ;;
    INC LR11 1 ; SET LR10 CR0 ;;
    LD.MULT R0 LR11 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
sum:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR14 sum ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{q}} ; ACC.ADD ;;
    {% if ob > 1 %}
    SET LR14 {{cr.ob}} ;;
    DEC LR14 1 ;;
    BGE.S LR5 LR14 tail ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; INC LR5 1 ; SET LR6 LR7 ; B block ;;
tail:
    {% endif %}
    ACTIVATE.QUANTIZE identity {{cr.ds_pair}}.H {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; INC LR3 {{stride}}{% if not (not dw and in0_d2 <= 128 // in0_d3) %} ; INC LR4 {{stride * ib}}{% endif %} ;;
    BLT.S LR3 {{cr.odims}}.H pixel ;;
    INC LR2 {{stride}} ; ADD LR4 LR4 {{cr.rowsteps}}.H ;;
    BLT.S LR2 {{cr.odims}}.L row ;;
    HALT ;;
