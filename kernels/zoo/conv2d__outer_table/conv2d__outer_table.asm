{% set ib = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set dw = cin == groups == cout %}
{% set q = cr.input_formats ~ '.L' %}
{% set oq = cr.output_formats ~ '.L' %}
{% set ds = cr.ds_pair ~ '.L' %}
{% set samples = 8 if dw and in0_d3 > 7 else 16 %}
{# Channel lanes already match the handed layout and are full except the tail.
   For a same-size depthwise stencil, each horizontal tap can cross at most
   one edge. Use the guard word to preload the first weight digit. #}
{% set short_dw = dw and stride == 1 and in0_d3 <= 7 and in0_d3 == out0_d3 %}
{% set wide_inner = dw and ib == 1 and (out0_d3 - 1) * stride < in0_d3 and kw > padding + 1 and in0_d3 >= kw %}
{% set clipped = wide_inner and stride == 2 and padding == 2 and kh == 5 and kw == 5 and 6 <= in0_d3 <= 126 and in0_d3 % 2 == 0 and in0_d2 >= 6 and out0_d3 == in0_d3//2 and out0_d2 == (in0_d2+1)//2 %}

{% macro dot_lane(prefetch, advance=false, branch='') %}
    {% for digit in range(3) %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1
        {% if not loop.last or prefetch %}; LD.MULT.CYCLIC LR11 {{cr.weights}} LR0{% endif %}
        {% if loop.first and advance %}; INC LR13 1{% endif %}
        {% if loop.last and branch %}; BLT.S LR13 LR14 {{branch}}{% endif %} ;;
    {% endfor %}
{% endmacro %}
{% macro clipped_taps(tag, start, end, digits) %}
    {# A fixed horizontal span lets the last digit advance directly to the
       next valid row. The branch sees the cursor before that advance. #}
    {% if tag != 'middle' %}SET LR7 LR13 ; ADD LR8 LR4 LR5{% if not start %} ; LD.MULT R0 LR7 {{cr.weights}}{% endif %} ;;{% endif %}
    {% if start %}INC LR8 {{start}} ; INC LR7 {{7*start}} ;;{% endif %}
clipped_ky_{{tag}}:
    {# The left span's next-row cursor may exceed the weights at exit. #}
    {% if start %}LD.MULT R0 LR7 {{cr.weights}} ;;{% endif %}
    {% for x in range(start, end) %}
    {% set last = loop.last %}
    {# Load the current input before advancing its address in the last digit. #}
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ;;
    {% for d in range(digits) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR7 {{1 if not loop.last else 8-digits+7*(5-end+start) if last else 8-digits}}{% if not (start and last and loop.last) %} ; LD.MULT R0 LR7 {{cr.weights}}{% endif %}
    {% if not last and loop.last %}; INC LR8 1{% endif %}
    {% if last and loop.last %}; INC LR8 {{in0_d3+1-(end-start)}} ; BLT.S LR7 LR14 clipped_ky_{{tag}}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% if tag != 'middle' %}B clipped_finish ;;{% endif %}
{% endmacro %}

{% macro clipped_stencil() %}
{% set sq = cr.output_formats ~ '.H' %}
    SET LR12 {{cr.idims}}.H ;;
    DEC LR12 2 ;;
clipped_row:
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR13 {{cr.tap_config}}.H ;;
    SET LR14 LR13 ; INC LR13 7 ;;
    INC LR14 147 ;;
    BGE.S LR2 CR1 clipped_bottom ;;
    INC LR5 {{2*in0_d3}} ; INC LR13 70 ;;
    # Select the first and last valid vertical tap once per output row.
clipped_bottom:
    SET LR15 LR2 ;;
    INC LR15 2 ;;
    BLT.S LR15 {{cr.idims}}.L clipped_row_ready ;;
    DEC LR14 35 ; DEC LR15 1 ;;
    BLT.S LR15 {{cr.idims}}.L clipped_row_ready ;;
    DEC LR14 35 ;;
clipped_row_ready:
    SET LR15 {{cr.tap_config}}.H ; SET LR7 {{cr.tap_config}}.H ; LD.MULT R0 LR7 {{cr.weights}} ;;
    INC LR15 {{7*(1+kh*kw)}} ;;
clipped_pixel:
    {% for d in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
    {% if not loop.last %}; INC LR7 1 ; LD.MULT R0 LR7 {{cr.weights}}{% else %}; BLT.S LR3 CR1 clipped_left{% endif %} ;;
    {% endfor %}
    BGE.S LR3 LR12 clipped_right ; SET LR7 LR13 ; ADD LR8 LR4 LR5 ; LD.MULT R0 LR7 {{cr.weights}} ;;
    {{clipped_taps('middle', 0, 5, 2)}}
clipped_finish:
    SET LR10 CR0 ; SET LR11 LR15 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ; ACTIVATE.QUANTIZE generic {{ds}} {{sq}} {{cr.samples}} LR10 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; INC LR11 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{sq}} {{cr.samples}} LR10 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    SET LR10 CR0 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{sq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{sq}} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{cr.ds_pair}}.H {{oq}} {{cr.out0}} LR1 ; INC LR3 2 ; INC LR4 2 ;;
    INC LR1 1 ; SET LR7 {{cr.tap_config}}.H ; LD.MULT R0 LR7 {{cr.weights}} ; BLT.S LR3 {{cr.odims}}.H clipped_pixel ;;
    INC LR2 2 ; ADD LR4 LR4 {{cr.rowsteps}}.H ;;
    BLT.S LR2 {{cr.odims}}.L clipped_row ;;
    HALT ;;
clipped_left:
    {{clipped_taps('left', 2, 5, 3)}}
clipped_right:
    {{clipped_taps('right', 0, 4, 3)}}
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

{% macro tap(tag, preloaded=false, digits=3, init_cursor=false) %}
    {% if dw %}
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0{% if not preloaded or init_cursor %} ; SET LR11 LR7{% endif %} ;;
    {% if not preloaded %}LD.MULT R0 LR11 {{cr.weights}} ;;{% endif %}
    {% for digit in range(digits) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD
        {% if not loop.last %}; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}{% endif %} ;;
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
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1{% if loop.last and dw %} ; BGE.S {{q}} {{cr.input_formats}}.H select_wide{% endif %} ;;{% endfor %}
{% macro stencil(s, digits, pitch=digits) %}
{% set short = short_dw and not s %}
{% set pipelined = dw and not short and (out0_d3 - 1) * stride < in0_d3 %}
{% set interior = s == '_wide' and wide_inner %}
{% set sq = cr.output_formats ~ '.H' if s else q %}
{% set quick = interior and stride == 2 %}
{% set samples = 2 if quick else samples %}
{% set control = 3 + (1 + kh * kw) * 10 %}
{% if interior %}
setup_wide:
    SET LR12 {{cr.idims}}.H ; SET LR13 CR0 ;;
    DEC LR12 {{kw - 1 - padding}}{% if padding %} ; INC LR13 {{padding}}{% endif %} ;;
{% endif %}
row{{s}}:
    SET LR3 CR0 ;;
pixel{{s}}:
    SET LR5 CR0 ; SET LR6 CR0 ;;
    {% if s %}SET LR6 {{cr.tap_config}}.H ; SET LR15 LR2 ;;
    {% if kh - padding - 1 > 0 %}INC LR15 {{kh - padding - 1}} ;;{% elif kh - padding - 1 < 0 %}DEC LR15 {{padding + 1 - kh}} ;;{% endif %}
    {% else %}INC LR6 4 ;;{% endif %}
block{{s}}:
    SET LR7 LR6 ; LD.MULT R0 LR6 {{cr.weights}} ;;
    {% for digit in range(digits) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
        {% if loop.last and pipelined %}; DEC LR7 {{digits - 1}}{% else %}; INC LR7 {{pitch - digits + 1 if loop.last else 1}}{% endif %}{% if not loop.last %} ; LD.MULT R0 LR7 {{cr.weights}}{% elif dw %} ; ADD LR8 LR4 LR5 ; SET LR9 LR2{% endif %} ;;
    {% endfor %}
    {% if not dw %}SET LR8 LR4 ; SET LR9 LR2 ;;{% endif %}
    {% if padding %}DEC LR9 {{padding}}{% if pipelined %} ; DEC LR8 {{ib}}{% endif %} ;;
    {% elif pipelined %}DEC LR8 {{ib}} ;;{% endif %}
    {% if short or (pipelined and not s) %}
    SET LR15 LR2 ;;
    {% if kh - padding - 1 > 0 %}INC LR15 {{kh - padding - 1}} ;;{% elif kh - padding - 1 < 0 %}DEC LR15 {{padding + 1 - kh}} ;;{% endif %}
    {% endif %}
    {% if interior %}
    {% if padding %}BLT.S LR3 LR13 ky{{s}} ;;{% endif %}
    BLT.S LR3 LR12 ky_inner{{s}} ;;
    {% endif %}
ky{{s}}:
    SET LR10 LR3 ;;
    {% if padding %}DEC LR10 {{padding}} ; BLT.S LR9 CR0 skip_ky{{s}} ;;{% endif %}
    BGE.S LR9 {{cr.idims}}.L skip_ky{{s}} ;;
    {% for x in range(kw) %}
    {% if short %}
    {% if x != padding %}
    LD.MULT R0 LR7 {{cr.weights}} ; SET LR11 LR7 ; {{'BLT.S' if x < padding else 'BGE.S'}} LR10 {{'CR0' if x < padding else cr.idims ~ '.H'}} skip_{{x}} ;;
    {% endif %}
    {{tap(x, x != padding)}}
    {% elif pipelined %}
    {# Loads see the advanced weight cursor; the guard sees the old column.
       All three cursors advance even when the horizontal guard is taken. #}
    INC LR7 {{pitch}} ; INC LR8 {{ib}} ; INC LR10 1 ; LD.MULT R0 LR7 {{cr.weights}}
        {% if x < padding %}; BLT.S LR10 CR0 skip_{{x}}{{s}}
         {% elif x > padding %}; BGE.S LR10 {{cr.idims}}.H {{'next_ky' ~ s if loop.last else 'skip_' ~ x ~ s}}{% endif %} ;;
    {{tap(x, true, digits, true)}}
    {% else %}
    {% if x < padding %}BLT.S LR10 CR0 skip_{{x}}{{s}} ;;{% endif %}
    BGE.S LR10 {{cr.idims}}.H skip_{{x}}{{s}} ;;
    {{tap(x, false, digits)}}
    {% endif %}
    {% if not pipelined or not loop.last %}
skip_{{x}}{{s}}:
    {% endif %}
    {% if not pipelined %}
    {% if s %}INC LR7 {{pitch}}{% else %}ADD LR7 LR7 {{cr.tap_config}}.L{% endif %} ; INC LR8 {{ib}} ; INC LR10 1 ;;
    {% endif %}
    {% endfor %}
    {% if not pipelined %}
    B next_ky{{s}} ;;
skip_ky{{s}}:
    {% if short or s or pipelined %}
    INC LR7 {{pitch * kw}} ; INC LR8 {{ib * kw}} ;;
    {% else %}
    {% for x in range(kw) %}ADD LR7 LR7 {{cr.tap_config}}.L{% if not loop.first %} ; INC LR8 {{ib}}{% endif %} ;;{% endfor %}
    INC LR8 {{ib}} ;;
    {% endif %}
    {% endif %}
next_ky{{s}}:
    {% if short or s %}
    INC LR9 1 ; ADD LR8 LR8 {{cr.rowsteps}}.L ;;
    {% else %}
    SET LR15 LR2 ; INC LR9 1 ; ADD LR8 LR8 {{cr.rowsteps}}.L ;;
    {% if kh - padding - 1 > 0 %}INC LR15 {{kh - padding - 1}} ;;{% elif kh - padding - 1 < 0 %}DEC LR15 {{padding + 1 - kh}} ;;{% endif %}
    {% endif %}
    {% if kh > 1 %}BLE.S LR9 LR15 ky{{s}} ;;{% endif %}

    {% if interior %}finish{{s}}:{% endif %}
    # Average sub-bin samples of the activation table, not the preactivations.
    SET LR10 CR0 ; SET LR11 CR0{% if not quick %} ; SET LR14 CR0{% endif %} ; LD.MULT R0 LR0 {{cr.weights}} ;;
    {% if quick %}
    INC LR11 {{[255, control]|min}} ;;
    {% if control > 255 %}INC LR11 {{control - 255}} ;;{% endif %}
    {% else %}
    INC LR14 {{samples - 2}}{% if pipelined %} ; INC LR7 {{pitch}}{% endif %} ;;
    {% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; LD.MULT R0 LR11 {{cr.weights}} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}
        ; ACTIVATE.QUANTIZE generic {{ds}} {{sq}} {{cr.samples}} LR10 ;;
sample{{s}}:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1
        ; ACTIVATE.QUANTIZE generic {{ds}} {{sq}} {{cr.samples}} LR10 {% if not quick %}; BLT.S LR10 LR14 sample{{s}}{% endif %} ;;
    INC LR11 1 ; SET LR10 CR0 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{sq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
sum{{s}}:
    {% if not quick %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{sq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR14 sum{{s}} ;;
    {% endif %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{sq}} ; ACC.ADD{% if quick %} ; ACTIVATE.QUANTIZE identity {{cr.ds_pair}}.H {{oq}} {{cr.out0}} LR1{% endif %} ;;
    {% if ob > 1 %}
    SET LR14 {{cr.blocks_formats}}.L ;;
    DEC LR14 1 ;;
    BGE.S LR5 LR14 tail{{s}} ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; INC LR5 1 ; SET LR6 LR7 ; B block{{s}} ;;
tail{{s}}:
    {% endif %}
    {% if not quick %}ACTIVATE.QUANTIZE identity {{cr.ds_pair}}.H {{oq}} {{cr.out0}} LR1 ;;{% endif %}
    INC LR1 1 ; INC LR3 {{stride}} ; INC LR4 {{stride * ib}} ;;
    BLT.S LR3 {{cr.odims}}.H pixel{{s}} ;;
    INC LR2 {{stride}} ; ADD LR4 LR4 {{cr.rowsteps}}.H ;;
    BLT.S LR2 {{cr.odims}}.L row{{s}} ;;
    HALT ;;
    {% if pipelined %}
skip_ky{{s}}:
    INC LR7 {{pitch * kw}} ; INC LR8 {{ib * kw}} ; B next_ky{{s}} ;;
    {% endif %}
    {% if interior %}
    {# In-bounds horizontal windows stream the next weight digit without
        per-tap guards. For stride two, use two weight digits here while
        retaining the third digit on the guarded horizontal edge path. #}
    {% set inner_digits = 2 if stride == 2 else digits %}
ky_inner{{s}}:
    {% if padding %}BLT.S LR9 CR0 skip_inner{{s}} ; INC LR7 {{pitch}} ;;{% endif %}
    BGE.S LR9 {{cr.idims}}.L skip_inner{{s}}{% if not padding %} ; INC LR7 {{pitch}}{% endif %} ; LD.MULT R0 LR7 {{cr.weights}} ;;
    {% for x in range(kw) %}
    {% set last = loop.last %}
    INC LR8 {{ib}} ; LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ;;
    {% for digit in range(inner_digits) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD
        {% if not loop.last or not last %}; INC LR7 {{pitch - inner_digits + 1 if loop.last else 1}} ; LD.MULT R0 LR7 {{cr.weights}}
        {% else %}; DEC LR7 {{inner_digits - 1}} ; INC LR9 1 ; ADD LR8 LR8 {{cr.rowsteps}}.L{% if kh > 1 %} ; BLT.S LR9 LR15 ky_inner{{s}}{% endif %}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    B finish{{s}} ;;
skip_inner{{s}}:
    INC LR7 {{pitch * (kw - 1)}} ; INC LR8 {{ib * kw}} ; INC LR9 1 ;;
    ADD LR8 LR8 {{cr.rowsteps}}.L{% if kh > 1 %} ; BLE.S LR9 LR15 ky_inner{{s}}{% endif %} ;;
    B finish{{s}} ;;
    {% endif %}
{% endmacro %}
{{stencil('', 3)}}
{% if dw %}
select_wide:
    BGE.S {{q}} {{cr.blocks_formats}}.H {{'setup_clipped' if clipped else 'setup_wide' if wide_inner else 'row_wide'}} ;;
{{stencil('_medium', 4, 7)}}
{# The strided single-block interior path uses three residual digits.
   Keep the seven-row pitch shared with the medium path's folded constants. #}
{% if clipped %}
setup_clipped:
{{clipped_stencil()}}
{% else %}
{{stencil('_wide', 3 if wide_inner and stride == 2 else 4, 7)}}
{% endif %}
{% endif %}
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ;;
