{% set ib = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set dw = cin == groups == cout %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.ds_pair ~ '.L' %}
{% set stream = dw and kh == 3 and kw == 3 and stride == 1 and padding <= 1 and in0_d2 == out0_d2 + 2 - 2 * padding and in0_d3 == out0_d3 + 2 - 2 * padding %}
{% set samples = 2 if stream else 8 if dw and in0_d3 > 7 else 16 if in0_d3 > 7 else 32 %}
{% set single_stream = stream and ob == 1 %}
{% set split = single_stream and padding == 1 and out0_d2 >= 3 and out0_d3 >= 3 %}

{% macro edge_pixel(y0, y1, x0, x1, repeat='') %}
    {% set digits = 2 if y0 == 0 and y1 == 3 and x0 == 0 and x1 == 3 else 3 %}
    {# Bias stays in cyclic slots 1–3. Set up both operands of the first tap
       during its three multiplies; slot zero streams the input window. #}
    MULT.RC.VE LR5 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; SET LR8 LR4 ; SET LR7 CR0 ;;
    MULT.RC.VE LR12 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{% if y0 %} ; ADD LR8 LR8 {{cr.idims}}.H{% endif %} ; INC LR7 {{7 + 3 * (3 * y0 + x0)}} ; LD.MULT R0 LR7 {{cr.weights}} ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{% if x0 %} ; INC LR8 1{% endif %} ; LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ;;
    {% for y in range(y0, y1) %}
    {% for x in range(x0, x1) %}
    {% set first = y == y0 and x == x0 %}
    {% set last = y == y1 - 1 and x == x1 - 1 %}
    {% if not first %}LD.MULT R0 LR7 {{cr.weights}} ;;{% endif %}
    {% for digit in range(digits) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD
        {% if not loop.last %}; INC LR7 1 ; LD.MULT R0 LR7 {{cr.weights}}{% endif %}
        {% if loop.first and not last %}; INC LR8 {{1 if x + 1 < x1 else 4 - (x1 - x0)}}{% endif %}
        {% if loop.last and not last %}; INC LR7 {{(3 if x + 1 < x1 else 3 * (4 + x0 - x1)) - digits + 1}}{% if x + 1 == x1 %} ; ADD LR8 LR8 {{cr.rowsteps}}.L{% endif %} ; LD.MULT.CYCLIC LR8 {{cr.in0}} LR0
        {% elif loop.last %}; SET LR11 CR0{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; SET LR10 CR0 ; LD.MULT R0 LR11 {{cr.weights}} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ; ACTIVATE.QUANTIZE generic {{ds}} {{q}} {{cr.samples}} LR10 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{q}} {{cr.samples}} LR10 ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    SET LR10 CR0 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR1 1 ; INC LR3 1 ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{cr.ds_pair}}.H {{oq}} {{cr.out0}} LR1{% if repeat %} ; BLT.S LR3 LR13 {{repeat}}{% endif %} ;;
{% endmacro %}

{% macro edge_row(tag, y0, y1) %}
{{tag}}:
    SET LR3 CR0 ;;
    {{edge_pixel(y0, y1, 1, 3)}}
{{tag}}_middle:
    {{edge_pixel(y0, y1, 0, 3, tag ~ '_middle')}}
    {{edge_pixel(y0, y1, 0, 2)}}
    {% if y1 < 3 %}HALT ;;{% else %}B edge_next_row ;;{% endif %}
{% endmacro %}

{% macro streamed_window(preloaded=false) %}
    {% if not preloaded %}
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ;;
    {% endif %}
    {% for t in range(9) %}
    LD.MULT R0 LR7 {{cr.weights}} ;;
    {% for digit in range(2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD
        {% if digit == 0 %}; LD.MULT R0 LR7 {{cr.weights}} ; INC LR7 1{% endif %}
        {% if digit == 0 and t < 8 %}; INC LR8 {{ib}}{% endif %}
        {% if digit == 1 and t % 3 == 2 and t < 8 %}; ADD LR8 LR8 {{cr.rowsteps}}.L{% endif %}
        {% if digit == 1 %}; INC LR7 2{% if t < 8 %}; LD.MULT.CYCLIC LR8 {{cr.in0}} LR0{% endif %}{% endif %} ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}

{% macro init_bias(fast=false) %}
    SET LR7 LR6 ; LD.MULT R0 LR6 {{cr.weights}}{% if fast %} ; SET LR8 LR4{% endif %} ;;
    {% for digit in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
        ; INC LR7 1{% if not loop.last %} ; LD.MULT R0 LR7 {{cr.weights}}{% elif fast %} ; LD.MULT.CYCLIC LR8 {{cr.in0}} LR0{% elif dw %} ; ADD LR8 LR4 LR5 ; SET LR9 LR2{% endif %} ;;
    {% endfor %}
{% endmacro %}

{% macro stream_store(fast=false) %}
    {% if padding %}SET LR11 CR0 ;;{% endif %}
    MULT.VE {{'LR0' if split else 'LR1'}} CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; LD.MULT R0 LR11 {{cr.weights}} ; INC LR11 1 ; SET LR10 CR0 ;;
    {% for i in range(samples) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD
        ; ACTIVATE.QUANTIZE generic {{ds}} {{q}} {{cr.samples}} LR10
        ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}{% if not loop.first %}; INC LR10 1{% endif %} ;;
    {% endfor %}
    LD.MULT.CYCLIC LR0 {{cr.samples}} LR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    {% for i in range(samples) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
        {% if not loop.last %}; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0
         {% elif single_stream %}; ACTIVATE.QUANTIZE identity {{cr.ds_pair}}.H {{oq}} {{cr.out0}} LR1
             ; INC LR1 1 ; INC LR3 {{stride}} ; INC LR4 {{stride * ib}}{% if fast %} ; BLT.S LR3 LR13 interior{% elif not split %} ; BLT.S LR3 LR14 pixel{% endif %}{% endif %} ;;
    {% endfor %}
{% endmacro %}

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
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ; SET LR11 LR7 ;;
    LD.MULT R0 LR11 {{cr.weights}} ;;
    {% for digit in range(3) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD
        {% if not loop.last %}; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}{% endif %}
        {% if loop.last and advance %}; ADD LR7 LR7 {{cr.tapstep}} ; INC LR8 {{ib}} ; INC LR10 1{% endif %} ;;
    {% endfor %}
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
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR15 CR0 ;;
    SUB LR4 LR4 {{cr.origin}} ; DEC LR15 1 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;{% endfor %}
    {% if split %}
    DEC LR1 1 ; SET LR5 CR0 ; SET LR7 CR0 ;;
    INC LR5 128 ; INC LR7 4 ; LD.MULT.CYCLIC LR7 {{cr.weights}} LR5 ;;
    SET LR12 LR5 ;;
    INC LR12 128 ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.weights}} LR12 ;;
    SET LR15 LR12 ;;
    INC LR15 128 ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.weights}} LR15 ;;
    SET LR13 {{cr.odims}}.H ; SET LR14 {{cr.odims}}.L ;;
    DEC LR13 2 ; DEC LR14 1 ;;
    {{edge_row('edge_top', 1, 3)}}
    {{edge_row('edge_middle', 0, 3)}}
edge_next_row:
    INC LR2 1 ; ADD LR4 LR4 {{cr.rowsteps}}.H ;;
    BLT.S LR2 LR14 edge_middle ;;
    {{edge_row('edge_bottom', 0, 2)}}
    {% else %}
    {% if stream %}
    LD.MULT R1 LR0 {{cr.weights}} ; SET LR11 CR0{% if single_stream %} ; DEC LR1 1{% endif %} ;;
    {% endif %}
    {% if single_stream %}
    # Keep the single block's weight base and the interior bounds live.
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR12 {{cr.idims}}.L ;;
    INC LR6 4 ; SET LR13 {{cr.idims}}.H ; DEC LR12 1 ;;
    DEC LR13 {{2 if split else 1}} ; SET LR14 {{cr.odims}}.H ;;
    DEC LR14 1 ;;
    {% endif %}
row:
    SET LR3 CR0 ;;
    {% if split %}
    # Check vertical bounds once per row. LR15 marks rows with an interior.
    SET LR15 CR0 ; BLE.S LR2 CR0 pixel ;;
    BGE.S LR2 LR12 pixel ;;
    INC LR15 1 ;;
    {% endif %}
pixel:
    {% if not single_stream %}
    SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR6 4 ;;
    {% endif %}
    {% if ob > 1 %}block:{% endif %}
    {{init_bias()}}
    {% if not dw %}SET LR8 LR4 ; SET LR9 LR2 ;;{% endif %}
    {% if stream and not split %}
    {% if padding %}
    BLE.S LR2 CR0 slow_window ;;
    BLE.S LR3 CR0 slow_window ;;
    {% if single_stream %}
    BGE.S LR2 LR12 slow_window ;;
    BGE.S LR3 LR13 slow_window ;;
    {% else %}
    SET LR15 {{cr.idims}}.L ;;
    DEC LR15 1 ;;
    BGE.S LR2 LR15 slow_window ;;
    SET LR15 {{cr.idims}}.H ;;
    DEC LR15 1 ;;
    BGE.S LR3 LR15 slow_window ;;
    {% endif %}
    {% endif %}
    {{streamed_window()}}
    {% if padding %}
    B window_done ;;
    slow_window:
    {% endif %}
    {% endif %}
    {% if not stream or padding %}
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
    ADD LR7 LR7 {{cr.tapstep}} ; INC LR8 {{ib}} ; INC LR10 1 ;;
    {% if dw %}next_{{x}}:{% endif %}
    {% endfor %}
    B next_ky ;;
skip_ky:
    {% for x in range(kw) %}ADD LR7 LR7 {{cr.tapstep}}{% if not loop.first %} ; INC LR8 {{ib}}{% endif %} ;;{% endfor %}
    INC LR8 {{ib}} ;;
next_ky:
    {% set limit = 'LR11' if split else 'LR15' %}
    SET {{limit}} LR2 ; INC LR9 1 ; ADD LR8 LR8 {{cr.rowsteps}}.L ;;
    {% if kh - padding - 1 > 0 %}INC {{limit}} {{kh - padding - 1}} ;;{% elif kh - padding - 1 < 0 %}DEC {{limit}} {{padding + 1 - kh}} ;;{% endif %}
    {% if kh > 1 %}BLE.S LR9 {{limit}} ky ;;{% endif %}
    {% if stream and padding and not split %}window_done:{% endif %}
    {% endif %}

    # Average sub-bin samples of the activation table, not the preactivations.
    {% if stream %}
    {{stream_store()}}
    {% if split %}
    BGT.S LR3 LR14 row_done ;;
    BLE.S LR15 CR0 pixel ;;
interior:
    # The last bias multiply preloads the first input; no per-tap bounds checks.
    {{init_bias(true)}}
    {{streamed_window(true)}}
    {{stream_store(true)}}
    B pixel ;;
row_done:
    {% endif %}
    {% else %}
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
    {% endif %}
    {% if ob > 1 %}
    SET LR14 {{cr.ob}} ;;
    DEC LR14 1 ;;
    BGE.S LR5 LR14 tail ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; INC LR5 1 ; SET LR6 LR7 ; B block ;;
tail:
    {% endif %}
    {% if not single_stream %}ACTIVATE.QUANTIZE identity {{cr.ds_pair}}.H {{oq}} {{cr.out0}} LR1 ;;{% endif %}
    {% if not single_stream %}INC LR1 1 ; INC LR3 {{stride}} ; INC LR4 {{stride * ib}} ;;{% endif %}
    {% if not single_stream %}BLT.S LR3 {{cr.odims}}.H pixel ;;{% endif %}
    INC LR2 {{stride}} ; ADD LR4 LR4 {{cr.rowsteps}}.H ;;
    BLT.S LR2 {{cr.odims}}.L row ;;
    HALT ;;
    {% endif %}
