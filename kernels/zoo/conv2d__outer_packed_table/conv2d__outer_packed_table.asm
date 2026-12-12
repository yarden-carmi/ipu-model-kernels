{% set ib = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set dw = cin == groups == cout %}
{% set packed = dw and in0_d1 % 16 == 0 %}
{% set ig = (2 * in0_d1 + 127) // 128 %}
{% set skew = in0_d1 % 128 %}
{% set q = cr.input_formats ~ '.L' %}
{% set oq = cr.output_formats ~ '.L' %}
{% set ds = cr.ds_pair ~ '.L' %}
{% set samples = 8 if dw and in0_d3 > 7 else 16 %}
{# Channel lanes already match the handed layout and are full except the tail.
   For a same-size depthwise stencil, each horizontal tap can cross at most
   one edge. Use the guard word to preload the first weight digit. #}
{% set short_dw = dw and stride == 1 and in0_d3 <= 7 and in0_d3 == out0_d3 %}
{% set stride_pair = packed and stride == 2 and in0_d1 <= 64 and kw == 3 and padding == 1 and 2*out0_d3 == in0_d3 %}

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

{# Each pair starts on a row boundary. The odd pixel may straddle two
   rows; the cyclic window reads those lanes directly, without a copy. #}
{% macro packed_tap(tag, digits) %}
    BLE.S LR12 CR0 even_{{tag}} ; SET LR11 LR7 ; SET LR14 LR8 ; LD.MULT R0 LR7 {{cr.weights}} ;;
    {% if in0_d1 >= 128 %}INC LR14 {{in0_d1 // 128}} ;;{% endif %}
    LD.MULT.CYCLIC LR14 {{cr.in0}} LR0 ;;
    {% if skew %}
    {% if skew <= 64 %}
    SET LR11 {{cr.blocks_formats}}.L ;;
    DEC LR11 1 ;;
    BGE.S LR5 LR11 odd_ready_{{tag}} ;;
    {% endif %}
    SET LR11 CR0 ; INC LR14 1 ;;
    INC LR11 128 ; LD.MULT.CYCLIC LR14 {{cr.in0}} LR11 ;;
    odd_ready_{{tag}}:
    SET LR11 LR7 ; SET LR14 CR0 ;;
    INC LR14 {{skew}} ; B mac_{{tag}} ;;
    {% else %}
    SET LR14 CR0 ; B mac_{{tag}} ;;
    {% endif %}
even_{{tag}}:
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ; SET LR14 CR0 ;;
mac_{{tag}}:
    {% for digit in range(digits) %}
    MULT.RC.VV LR14 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD
        {% if not loop.last %}; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}{% endif %} ;;
    {% endfor %}
{% endmacro %}

{# The common two-digit path fixes the slot and address offset at render
   time, avoiding address normalization in the horizontal tap loop. #}
{% macro packed_row(parity, digits, pitch, tag) %}
    {% for x in range(kw) %}
    {% set slot = (parity + x - padding) % 2 %}
    {% set offset = ((parity + x - padding - slot) // 2 + (padding + 1) // 2) * ig + slot * (in0_d1 // 128) %}
    BLT.S LR10 CR0 advance_{{tag}}_{{x}} ; SET LR14 LR8 ; SET LR11 LR7 ;;
    BGE.S LR10 {{cr.idims}}.H advance_{{tag}}_{{x}} ; LD.MULT R0 LR7 {{cr.weights}} {% if offset %}; INC LR14 {{offset}}{% endif %} ;;
    LD.MULT.CYCLIC LR14 {{cr.in0}} LR0 ;;
    {% if slot and skew %}
    INC LR14 1 ; LD.MULT.CYCLIC LR14 {{cr.in0}} LR6 ;;
    {% endif %}
    {% for digit in range(digits) %}
    MULT.RC.VV {{'LR12' if slot else 'LR0'}} R0 0 LR0 {{ds}} {{q}} ; ACC.ADD
        {% if not loop.last %}; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}{% endif %} ;;
    {% endfor %}
advance_{{tag}}_{{x}}:
    INC LR7 {{pitch}} ; INC LR10 1 {% if loop.last %}; B next_ky_medium{% endif %} ;;
    {% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR15 CR0 ;;
    SUB LR4 LR4 {{cr.origin}}.L ; DEC LR15 1 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1{% if loop.last and dw %} ; BGE.S {{q}} {{cr.input_formats}}.H select_wide{% endif %} ;;{% endfor %}
{% macro stencil(s, digits, pitch=digits) %}
{% set short = short_dw and not s and not packed %}
{% set pipelined = not packed and s == '_medium' and (out0_d3 - 1) * stride < in0_d3 %}
{% set linear = packed and s == '_medium' and (skew == 0 or skew > 64) %}
{% set interior = pipelined and in0_d3 >= kw and kw > padding + 1 %}
{% set sq = cr.output_formats ~ '.H' if s else q %}
    {% if interior %}
    SET LR12 {{cr.idims}}.H ; SET LR13 CR0 ;;
    DEC LR12 {{kw - 1 - padding}}{% if padding %} ; INC LR13 {{padding}}{% endif %} ;;
    {% endif %}
row{{s}}:
    SET LR3 CR0 {% if packed %}; SET LR13 CR0{% endif %} ;;
pixel{{s}}:
    SET LR5 CR0 ; SET LR6 CR0 ;;
    {% if s or packed %}{% if s %}SET LR6 {{cr.origin if s == '_wide' else cr.tap_config}}.H{% else %}INC LR6 4{% endif %} ; SET LR15 LR2 ;;
    {% if kh - padding - 1 > 0 %}INC LR15 {{kh - padding - 1}} ;;{% elif kh - padding - 1 < 0 %}DEC LR15 {{padding + 1 - kh}} ;;{% endif %}
    {% else %}INC LR6 4 ;;{% endif %}
block{{s}}:
    SET LR7 LR6 ; LD.MULT R0 LR6 {{cr.weights}} ;;
    {% for digit in range(digits) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
        {% if loop.last and pipelined %}; DEC LR7 {{digits - 1}}{% else %}; INC LR7 {{pitch - digits + 1 if loop.last else 1}}{% endif %}{% if not loop.last %} ; LD.MULT R0 LR7 {{cr.weights}}{% elif dw %} ; ADD LR8 LR4 LR5 ; SET LR9 LR2{% endif %} ;;
    {% endfor %}
    {% if not dw %}SET LR8 LR4 ; SET LR9 LR2 ;;{% endif %}
    {% if stride_pair %}
    SET LR12 CR0 ; SET LR6 CR0 ;;
    INC LR12 {{skew}} ; INC LR6 128 ;;
    {% elif linear %}
    SET LR6 CR0 ; SET LR12 CR0 ;;
    INC LR6 128 {% if skew %}; INC LR12 {{skew}}{% endif %} ;;
    {% endif %}
    {% if padding %}DEC LR9 {{padding}}{% if pipelined %} ; DEC LR8 {{ib}}{% endif %} ;;
    {% elif pipelined %}DEC LR8 {{ib}} ;;{% endif %}
    {% if interior %}
    {% if padding %}BLT.S LR3 LR13 ky{{s}} ;;{% endif %}
    BLT.S LR3 LR12 ky_interior ;;
    {% endif %}
    {% if short %}
    SET LR15 LR2 ;;
    {% if kh - padding - 1 > 0 %}INC LR15 {{kh - padding - 1}} ;;{% elif kh - padding - 1 < 0 %}DEC LR15 {{padding + 1 - kh}} ;;{% endif %}
    {% endif %}
ky{{s}}:
    SET LR10 LR3 ;;
    {% if padding %}DEC LR10 {{padding}} ; BLT.S LR9 CR0 skip_ky{{s}} ;;{% endif %}
    BGE.S LR9 {{cr.idims}}.L skip_ky{{s}} ;;
    {% if stride_pair %}
    {# For even centers the center and right tap share one physical row. #}
    BZ LR3 left_pad{{s}} ; SET LR11 LR7 ;;
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ;;
    LD.MULT R0 LR11 {{cr.weights}} ;;
    {% for d in range(digits) %}
    MULT.RC.VV LR12 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    {% endfor %}
    B center_pair{{s}} ;;
left_pad{{s}}:
    INC LR11 {{pitch}} ; LD.MULT R0 LR11 {{cr.weights}} ;;
center_pair{{s}}:
    SET LR14 LR8 ;;
    INC LR14 1 ; LD.MULT.CYCLIC LR14 {{cr.in0}} LR0 ;;
    {% for x in range(2) %}
    {% set right = loop.last %}
    {% for d in range(digits) %}
    MULT.RC.VV {{'LR12' if right else 'LR0'}} R0 0 LR0 {{ds}} {{q}} ; ACC.ADD
    {% if not (right and loop.last) %}; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    B next_ky{{s}} ; INC LR7 {{pitch * kw}} ;;
skip_ky{{s}}:
    INC LR7 {{pitch * kw}} ;;
    {% elif linear %}
    {% if stride == 1 %}BGT.S LR13 CR0 packed_row_odd ;;{% endif %}
    {{packed_row(0, digits, pitch, 'even')}}
    {% if stride == 1 %}
packed_row_odd:
    {{packed_row(1, digits, pitch, 'odd')}}
    {% endif %}
skip_ky{{s}}:
    INC LR7 {{pitch * kw}} ;;
    {% elif packed %}
    {# The horizontal loop advances one group after each odd slot. #}
    SET LR12 LR13 ;;
    {% if padding % 2 %}
    SET LR12 CR0 ; BGT.S LR13 CR0 packed_start{{s}} ;;
    INC LR12 1 ; B packed_tap{{s}} ;;
packed_start{{s}}:
    INC LR8 {{ig}} ;;
    {% endif %}
packed_tap{{s}}:
    BLT.S LR10 CR0 packed_advance{{s}} ;;
    BGE.S LR10 {{cr.idims}}.H packed_advance{{s}} ;;
    {{packed_tap(s, digits)}}
packed_advance{{s}}:
    INC LR7 {{pitch}} ; INC LR10 1 ; BGT.S LR12 CR0 packed_odd{{s}} ;;
    INC LR12 1 ; B packed_next{{s}} ;;
packed_odd{{s}}:
    SET LR12 CR0 ; INC LR8 {{ig}} ;;
packed_next{{s}}:
    SET LR14 LR3 ;;
    {% if kw != padding %}{{'INC' if kw > padding else 'DEC'}} LR14 {{(kw-padding)|abs}} ;;{% endif %}
    BLT.S LR10 LR14 packed_tap{{s}} ;;
    {% set left = -((padding + 1) // 2) %}
    {% set delta = (kw - padding) // 2 - left %}
    {% if (kw - padding) % 2 %}
    BLE.S LR13 CR0 packed_reset{{s}} ;;
    DEC LR8 {{ig}} ;;
packed_reset{{s}}:
    {% endif %}
    {% if delta %}DEC LR8 {{delta * ig}} ;;{% endif %}
    B next_ky{{s}} ;;
skip_ky{{s}}:
    INC LR7 {{pitch * kw}} ;;
    {% else %}{% for x in range(kw) %}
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
    {% if short or s %}
    INC LR7 {{pitch * kw}} ; INC LR8 {{ib * kw}} ;;
    {% else %}
    {% for x in range(kw) %}ADD LR7 LR7 {{cr.tap_config}}.L{% if not loop.first %} ; INC LR8 {{ib}}{% endif %} ;;{% endfor %}
    INC LR8 {{ib}} ;;
    {% endif %}
    {% endif %}
    {% endif %}
next_ky{{s}}:
    {% if short or s or packed %}
    INC LR9 1 ; ADD LR8 LR8 {{cr.rowsteps}}.L ;;
    {% else %}
    SET LR15 LR2 ; INC LR9 1 ; ADD LR8 LR8 {{cr.rowsteps}}.L ;;
    {% if kh - padding - 1 > 0 %}INC LR15 {{kh - padding - 1}} ;;{% elif kh - padding - 1 < 0 %}DEC LR15 {{padding + 1 - kh}} ;;{% endif %}
    {% endif %}
    {% if kh > 1 %}BLE.S LR9 LR15 ky{{s}} ;;{% endif %}

    {% if interior %}finish_medium:{% endif %}
    # Average sub-bin samples of the activation table, not the preactivations.
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    INC LR14 {{samples - 2}}{% if pipelined %} ; INC LR7 {{pitch}}{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; LD.MULT R0 LR11 {{cr.weights}} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}
        ; ACTIVATE.QUANTIZE generic {{ds}} {{sq}} {{cr.samples}} LR10 ;;
sample{{s}}:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1
        ; ACTIVATE.QUANTIZE generic {{ds}} {{sq}} {{cr.samples}} LR10 ; BLT.S LR10 LR14 sample{{s}} ;;
    INC LR11 1 ; SET LR10 CR0 ;;
    LD.MULT R0 LR11 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{sq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
sum{{s}}:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{sq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR14 sum{{s}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{sq}} ; ACC.ADD ;;
    {% if ob > 1 %}
    SET LR14 {{cr.blocks_formats}}.L ;;
    DEC LR14 1 ;;
    BGE.S LR5 LR14 tail{{s}} ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; INC LR5 1 ; SET LR6 LR7 ; B block{{s}} ;;
tail{{s}}:
    {% endif %}
    ACTIVATE.QUANTIZE identity {{cr.ds_pair}}.H {{oq}} {{cr.out0}} LR1 ;;
    {% if packed and stride == 1 %}
    INC LR1 1 ; INC LR3 1 ; BGT.S LR13 CR0 odd_pixel{{s}} ;;
    INC LR13 1 ; B next_pixel{{s}} ;;
odd_pixel{{s}}:
    SET LR13 CR0 ; INC LR4 {{ig}} ;;
next_pixel{{s}}:
    {% else %}
    INC LR1 1 ; INC LR3 {{stride}} ; INC LR4 {{ig if packed else stride * ib}} ;;
    {% endif %}
    BLT.S LR3 {{cr.odims}}.H pixel{{s}} ;;
    INC LR2 {{stride}} ; ADD LR4 LR4 {{cr.rowsteps}}.H ;;
    BLT.S LR2 {{cr.odims}}.L row{{s}} ;;
    HALT ;;
    {% if pipelined %}
skip_ky{{s}}:
    INC LR7 {{pitch * kw}} ; INC LR8 {{ib * kw}} ; B next_ky{{s}} ;;
    {% endif %}
    {% if interior %}
    # The entire horizontal window is in bounds. Each residual MAC preloads
    # the first weight digit of the next tap; only the input load stands alone.
ky_interior:
    {% if padding %}BLT.S LR9 CR0 skip_interior ; INC LR7 {{pitch}} ;;{% endif %}
    BGE.S LR9 {{cr.idims}}.L skip_interior{% if not padding %} ; INC LR7 {{pitch}}{% endif %} ; LD.MULT R0 LR7 {{cr.weights}} ;;
    {% for x in range(kw) %}
    INC LR8 {{ib}} ; LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR7 1 ; LD.MULT R0 LR7 {{cr.weights}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD
        {% if not loop.last %}; INC LR7 1 ; LD.MULT R0 LR7 {{cr.weights}}
        {% else %}; DEC LR7 1 ; INC LR9 1 ; ADD LR8 LR8 {{cr.rowsteps}}.L{% endif %} ;;
    {% endfor %}
    {% if kh > 1 %}BLE.S LR9 LR15 ky_interior ;;{% endif %}
    B finish_medium ;;
skip_interior:
    # The guard has already advanced the weight cursor by one tap.
    INC LR7 {{pitch * (kw - 1)}} ; INC LR8 {{ib * kw}} ; INC LR9 1 ;;
    ADD LR8 LR8 {{cr.rowsteps}}.L ;;
    {% if kh > 1 %}BLE.S LR9 LR15 ky_interior ;;{% endif %}
    B finish_medium ;;
    {% endif %}
{% endmacro %}
{{stencil('', 3)}}
{% if dw %}
select_wide:
    BGE.S {{q}} {{cr.blocks_formats}}.H row_wide ;;
{{stencil('_medium', 2)}}
{{stencil('_wide', 7)}}
{% endif %}
