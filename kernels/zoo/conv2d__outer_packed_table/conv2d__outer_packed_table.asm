{% set ip = [1, 128 // cin] | max %}
{% set op = [1, 128 // cout] | max %}
{% set ib = (cin + 127) // 128 %}
{% set ob = (cout + 127) // 128 %}
{% set dw = cin == groups == cout and (ip == 1 or cin % 16 == 0) %}
{% set stride_pack = dw and cin == 32 and stride == 2 and padding == 1 and kh == kw == 3 and in0_d3 == 2*out0_d3 and out0_d3 % ip == 0 %}
{% set digits = 3 if dw or cin <= 32 else 1 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.ds_pair ~ '.L' %}
{# Stride-two windows with two 64-channel pixels per row.
   Each output half has its own folded weights, zero in the other half. #}
{% set paired = dw and cin == 64 and stride == 2 and out0_d3 % 2 == 0 and in0_d3 >= 2 * out0_d3 + 1 - padding %}
{% set fused_pair = paired and kh == 3 and kw == 3 and padding <= 1 and (padding == 0 or in0_d3 == 2 * out0_d3) %}
{% set unit_pair = dw and cin in [16, 32, 64] and stride == 1 and padding == 1 and kh == kw == 3 and in0_d3 == out0_d3 and out0_d3 % ip == 0 %}
{% set short_sweep = unit_pair and act_out0 == 'silu' %}
{% set fast_pair = short_sweep and out0_d3 >= 16 and out0_d2 >= 3 %}
{% set samples = 4 if stride_pack or short_sweep or (cin == 64 and groups == 64 and stride == 2 and out0_d3 == 64) else 16 %}

{% macro unit_window() %}
    # One cyclic window makes two adjacent pixels in the same MULT.
    ADD LR8 LR4 LR5 ; SET LR7 CR0 ; SET LR14 CR0 ;;
    INC LR14 1 ; SET LR10 LR3 ;;
    INC LR10 {{ip}} ;;
    BEQ LR5 CR0 unit_left ;;
    DEC LR7 1 ;;
    BLT.S LR10 {{cr.odims}}.H unit_interior ;;
    SET LR14 CR0 ; INC LR6 54 ; B unit_interior ;;
unit_left:
    INC LR6 27 ;;
unit_interior:
    SET LR10 LR2 ;;
    {% for y in range(3) %}
    {% if y == 0 %}BLT.S LR10 CR0 unit_skip_{{y}} ;;{% endif %}
    {% if y == 2 %}BGE.S LR10 {{cr.idims}}.L unit_skip_{{y}} ;;{% endif %}
    ADD LR11 LR8 LR7 ;;
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ;;
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR12 ; ADD LR11 LR8 LR14 ;;
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR15 ;;
    LD.MULT R0 LR6 {{cr.weights}} ;;
    {% for x in range(3) %}
    {% for d in range(digits) %}
    MULT.RC.VV {{['LR9','LR12','LR13'][x]}} R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR6 1
        {% if x != 2 or not loop.last %}; LD.MULT R0 LR6 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% if y != 1 %}
    B unit_next_{{y}} ;;
unit_skip_{{y}}:
    INC LR6 9 ;;
unit_next_{{y}}:
    {% endif %}
    {% if y < 2 %}ADD LR8 LR8 {{cr.rowstep}} ; INC LR10 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}

{% macro interior_window() %}
    # Keep the three input pointers one packed row apart. The last tap
    # of each scanline preloads the left row for the next scanline.
    LD.MULT.CYCLIC LR7 {{cr.in0}} LR0 ;;
    {% for y in range(3) %}
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR12 ;;
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR15 ;;
    LD.MULT R0 LR6 {{cr.weights}} {% if y != 2 %}; ADD LR7 LR7 {{cr.rowstep}} ; ADD LR8 LR8 {{cr.rowstep}} ; ADD LR10 LR10 {{cr.rowstep}}{% endif %} ;;
    {% for x in range(3) %}
    {% for d in range(digits) %}
    MULT.RC.VV {{['LR9','LR12','LR13'][x]}} R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR6 1
    {% if x != 2 or not loop.last %}
    ; LD.MULT R0 LR6 {{cr.weights}}
    {% elif y != 2 %}
    ; LD.MULT.CYCLIC LR7 {{cr.in0}} LR0
    {% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% endfor %}
{% endmacro %}

{% macro stride_window() %}
    # The output pack spans two input packs. A shifted window aligns each
    # output slot with its own three input pixels; weights gate the other slots.
    ADD LR8 LR4 LR5 ; SET LR10 LR2 ; SET LR7 CR0 ;;
    SET LR9 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR9 96 ; INC LR11 128 ; INC LR12 160 ;;
    INC LR13 192 ; INC LR14 224 ; INC LR15 128 ;;
    INC LR15 128 ;;
    {% for y in range(3) %}
    {% if y == 0 %}BLT.S LR10 CR0 stride_skip ;;{% endif %}
    SET LR7 LR8 ;;
    BEQ LR5 CR0 stride_no_prev_{{y}} ;;
    DEC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.in0}} LR0 ;;
stride_no_prev_{{y}}:
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR11 ; SET LR7 LR8 ;;
    INC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.in0}} LR15 ;;
    LD.MULT R0 LR6 {{cr.weights}} ;;
    {% for k in range(6) %}
    {% if k == 0 %}BEQ LR5 CR0 stride_left_{{y}} ;;{% endif %}
    {% for d in range(digits) %}
    MULT.RC.VV {{['LR9','LR11','LR12','LR13','LR14','LR15'][k]}} R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR6 1
        {% if k != 5 or not loop.last %}; LD.MULT R0 LR6 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    {% if k == 0 %}
    B stride_center_{{y}} ;;
stride_left_{{y}}:
    INC LR6 {{digits}} ; LD.MULT R0 LR6 {{cr.weights}} ;;
stride_center_{{y}}:
    {% endif %}
    {% endfor %}
    {% if y == 0 %}
    B stride_advance ;;
stride_skip:
    INC LR6 {{6*digits}} ;;
stride_advance:
    {% endif %}
    {% if y < 2 %}ADD LR8 LR8 {{cr.rowstep}} ;;{% endif %}
    {% endfor %}
{% endmacro %}

{% macro fused_window() %}
    # Three packed input rows cover both adjacent output windows for each ky.
    ADD LR8 LR4 LR5 ; SET LR9 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR9 64 ; INC LR12 128 ; INC LR13 192 ;;
    INC LR14 128 ; INC LR15 128 ;;
    INC LR15 128 ; SET LR7 LR6 ; SET LR10 LR2 ;;
    INC LR7 {{kh * kw * digits}} ;;
    {% for y in range(kh) %}
    {% if padding %}
    {% if y == 0 %}BLT.S LR10 CR0 fused_skip_{{y}} ;;{% endif %}
    {% if y == kh - 1 %}BGE.S LR10 {{cr.idims}}.L fused_skip_{{y}} ;;{% endif %}
    {% endif %}
    SET LR11 LR8 ;;
    {% if padding %}
    BEQ LR5 CR0 fused_no_prev_{{y}} ;;
    DEC LR11 1 ;;
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ;;
    INC LR11 1 ;;
fused_no_prev_{{y}}:
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR14 ;;
    INC LR11 1 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR15 ;;
    {% else %}
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ;;
    INC LR11 1 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR14 ;;
    INC LR11 1 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR15 ;;
    {% endif %}
    LD.MULT R0 LR6 {{cr.weights}} ;;
    {% for half in range(2) %}
    {% set cursor = 'LR6' if half == 0 else 'LR7' %}
    {% for x in range(kw) %}
    {% set index = ['LR0', 'LR9', 'LR12', 'LR13', 'LR15'][x + half + padding] %}
    {% if padding and half == 0 and x == 0 %}
    BEQ LR5 CR0 fused_left_{{y}} ;;
    {% endif %}
    {% for d in range(digits) %}
    MULT.RC.VV {{index}} R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC {{cursor}} 1
      {% if not (half == 1 and x == kw - 1 and d == digits - 1) %}
      ; LD.MULT R0 {{('LR7' if half == 0 else 'LR6') if x == kw - 1 and d == digits - 1 else cursor}} {{cr.weights}}
      {% endif %}
      ;;
    {% endfor %}
    {% if padding and half == 0 and x == 0 %}
    B fused_center_{{y}} ;;
fused_left_{{y}}:
    INC LR6 {{digits}} ; LD.MULT R0 LR6 {{cr.weights}} ;;
fused_center_{{y}}:
    {% endif %}
    {% endfor %}
    {% endfor %}
    {% if padding and y != 1 %}
    B fused_advance_{{y}} ;;
fused_skip_{{y}}:
    INC LR6 {{kw * digits}} ; INC LR7 {{kw * digits}} ;;
fused_advance_{{y}}:
    {% endif %}
    {% if y < kh - 1 %}ADD LR8 LR8 {{cr.rowstep}} ; INC LR10 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}

{% macro paired_window(half) %}
    ADD LR8 LR4 LR5 ; SET LR9 LR2 ; SET LR14 LR2 ;;
    INC LR14 {{kh}} {% if half and not padding %}; INC LR8 1{% endif %} ;;
paired_ky_{{half}}:
    {% if padding %}
    BLT.S LR9 CR0 paired_skip_{{half}} ;;
    BGE.S LR9 {{cr.idims}}.L paired_skip_{{half}} ;;
    {% endif %}
    SET LR11 LR8 ;;
    {% for x in range(kw) %}
    {% if x == 0 or x == (1 if padding else 2) %}
    {% if x == 0 and padding and not half %}
    BEQ LR5 CR0 paired_left ;;
    DEC LR11 1 ;;
    {% elif x > 0 %}
    INC LR11 1 ;;
    {% endif %}
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR13 ;;
    {% endif %}
    LD.MULT R0 LR6 {{cr.weights}} ;;
    {% for d in range(digits) %}
    MULT.RC.VV {{'LR12' if (((x - padding) % 2) != half) else 'LR13'}} R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR6 1
    {% if not loop.last %}; LD.MULT R0 LR6 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    {% if x == 0 and padding and not half %}
    B paired_next_x ;;
paired_left:
    INC LR6 {{digits}} ; DEC LR11 1 ;;
paired_next_x:
    {% endif %}
    {% endfor %}
    {% if padding %}
    B paired_advance_{{half}} ;;
paired_skip_{{half}}:
    INC LR6 {{kw * digits}} ;;
paired_advance_{{half}}:
    {% endif %}
    INC LR9 1 ; ADD LR8 LR8 {{cr.rowstep}} ;;
    BLT.S LR9 LR14 paired_ky_{{half}} ;;
{% endmacro %}

{% macro products(tag, n) %}
    LD.MULT R0 LR11 {{cr.in0}} ; SET LR13 LR12 ; SET LR14 LR12 ;;
    {% if n > 1 %}INC LR14 {{n - 1}} ;{% endif %} LD.MULT.CYCLIC LR6 {{cr.weights}} LR0 ;;
    DEC LR13 1 {% if digits == 1 %}; DEC LR14 1{% endif %} ;;
channel_{{tag}}:
    {% for d in range(digits) %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ds}} {{q}} ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{cr.weights}} LR0 ; INC LR6 1
    {% if loop.first %}; INC LR13 1{% endif %}
    {% if loop.last %}; BLT.S LR13 LR14 channel_{{tag}}{% endif %} ;;
    {% endfor %}
{% endmacro %}

{% macro tap(tag) %}
    SET LR11 LR8 ; SET LR12 CR0 ; SET LR15 LR10 ;;
    {% if ip > 1 %}
    {# Binary quotient and remainder, without a variable-trip divide loop. #}
    {% for bit in [7, 6, 5, 4, 3, 2, 1, 0] %}
    {% set step = ip * (2 ** bit) %}
    {% if step < in0_d3 %}
    SET LR14 LR15 ;;
    DEC LR14 {{[255, step] | min}} ;;
    {% if step > 255 %}DEC LR14 {{step - 255}} ;;{% endif %}
    BLT.S LR14 CR0 quotient_{{tag}}_{{bit}} ;;
    SET LR15 LR14 ; INC LR11 {{2 ** bit}} ;;
quotient_{{tag}}_{{bit}}:
    {% endif %}
    {% endfor %}
    {% for bit in [6, 5, 4, 3, 2, 1, 0] %}
    {% set step = 2 ** bit %}
    {% if step < ip %}
    SET LR14 LR15 ;;
    DEC LR14 {{step}} ;;
    BLT.S LR14 CR0 remainder_{{tag}}_{{bit}} ;;
    SET LR15 LR14 ; INC LR12 {{cin * step}} ;;
remainder_{{tag}}_{{bit}}:
    {% endif %}
    {% endfor %}
    {% else %}
    {% for b in range(ib) %}ADD LR11 LR11 LR10 ;;{% endfor %}
    {% endif %}
    {% if dw %}
    ADD LR11 LR11 LR5 ; SUB LR12 LR12 LR7 ; SET LR13 CR0 ;;
    INC LR12 128 ; INC LR13 128 ;;
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR13 ;;
    LD.MULT R0 LR6 {{cr.weights}} ;;
    {% for d in range(digits) %}
    MULT.RC.VV LR12 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD
    ; INC LR6 1 {% if not loop.last %}; LD.MULT R0 LR6 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    {% else %}
    {% if cin >= 128 %}
    SET LR15 LR11 ;;
    INC LR15 {{cin // 128}} ;;
chunks_{{tag}}:
    {{products(tag ~ '_full', 128)}}
    INC LR11 1 ;;
    BLT.S LR11 LR15 chunks_{{tag}} ;;
    {% endif %}
    {% if cin % 128 %}{{products(tag ~ '_tail', cin % 128)}}{% endif %}
    {% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ;;
    {% if padding %}DEC LR2 {{padding}} ; SUB LR4 LR4 {{cr.origin}} ;;{% endif %}
    SET LR15 CR0 ;;
    DEC LR15 1 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;{% endfor %}
    {% if unit_pair %}
    SET LR9 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR9 {{128-cin}} ; INC LR12 128 ; INC LR13 {{128+cin}} ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
    INC LR15 128 ;;
    {% endif %}
row:
    SET LR3 CR0 ;;
    {% if paired or unit_pair or stride_pack %}SET LR5 CR0 ;;{% endif %}
pixel_group:
    {% if not paired and not unit_pair and not stride_pack %}SET LR5 CR0 ;{% endif %} SET LR6 CR0 ;;
    INC LR6 4 ;;
block:
    SET LR7 CR0 ; LD.MULT R0 LR6 {{cr.weights}} ;;
    {% for d in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
    ; INC LR6 1 {% if not loop.last %}; LD.MULT R0 LR6 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    {% if stride_pack %}
    {{stride_window()}}
    INC LR5 2 ; INC LR3 8 ;;
    {% elif unit_pair %}
    {% if fast_pair %}
    ADD LR8 LR4 LR5 ; SET LR10 LR2 ; SET LR7 LR2 ;;
    INC LR10 2 ; BLT.S LR7 CR0 unit_edge ;;
    ADD LR7 LR8 CR0 ; BGE.S LR10 {{cr.idims}}.L unit_edge ;;
    SET LR10 LR8 ; DEC LR7 1 ; BEQ LR5 CR0 unit_edge ;;
    INC LR10 1 ; SET LR11 LR3 ;;
    INC LR11 {{ip}} ;;
    BGE.S LR11 {{cr.odims}}.H unit_edge ;;
    {{interior_window()}}
    INC LR5 1 ; INC LR3 {{ip}} ; B activate ;;
unit_edge:
    {% endif %}
    {{unit_window()}}
    INC LR5 1 ; INC LR3 {{ip}} ;;
    {% elif fused_pair %}
    {{fused_window()}}
    INC LR5 2 ; INC LR3 4 ;;
    {% elif paired %}
    SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR12 192 ; INC LR13 128 ;;
    {{paired_window(0)}}
    DEC LR12 128 ;;
    {{paired_window(1)}}
    INC LR5 2 ; INC LR3 4 ;;
    {% else %}
slot:
    SET LR8 LR4 ; SET LR9 LR2 ;;
ky:
    BLT.S LR9 CR0 skip_ky ;;
    BGE.S LR9 {{cr.idims}}.L skip_ky ;;
    SET LR10 LR3 ;;
    {% if padding %}DEC LR10 {{padding}} ;;{% endif %}
    {% for x in range(kw) %}
    {% if x < padding %}BLT.S LR10 CR0 skip_{{x}} ;;{% endif %}
    BGE.S LR10 {{cr.idims}}.H skip_{{x}} ;;
    {{tap(x)}}
    B next_{{x}} ;;
skip_{{x}}:
    ADD LR6 LR6 {{cr.tapstep}} ;;
next_{{x}}:
    {% if not loop.last %}INC LR10 1 ;;{% endif %}
    {% endfor %}
    B next_ky ;;
skip_ky:
    {% for x in range(kw) %}ADD LR6 LR6 {{cr.tapstep}} ;;{% endfor %}
next_ky:
    SET LR15 LR2 ;;
    INC LR15 {{kh}} ;;
    INC LR9 1 ; ADD LR8 LR8 {{cr.rowstep}} ;;
    BLT.S LR9 LR15 ky ;;
    {% if op > 1 %}
    INC LR7 {{cout}} ; INC LR3 {{stride}} ;;
    BGE.S LR3 {{cr.odims}}.H activate ;;
    BLT.S LR7 {{cr.packing}}.H slot ;;
    {% endif %}
    {% endif %}
activate:
    # Sample across one LUT bin to reduce staircase error.
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    INC LR14 {{samples - 2}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}
        ; ACTIVATE.QUANTIZE generic {{ds}} {{q}} {{cr.samples}} LR10 ;;
sample:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1
        ; ACTIVATE.QUANTIZE generic {{ds}} {{q}} {{cr.samples}} LR10 ; BLT.S LR10 LR14 sample ;;
    INC LR11 1 ; SET LR10 CR0 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
sum:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR14 sum ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{q}} ; ACC.ADD ;;
    {% if ob > 1 %}
    SET LR14 CR0 ;;
    INC LR14 {{ob - 1}} ;;
    BGE.S LR5 LR14 tail ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; INC LR5 1 ; B block ;;
    {% elif op > 1 %}
    BGE.S LR3 {{cr.odims}}.H tail ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; B pixel_group ;;
    {% endif %}
tail:
    ACTIVATE.QUANTIZE identity {{cr.ds_pair}}.H {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 {% if op == 1 %}; INC LR3 {{stride}}{% endif %} ;;
    BLT.S LR3 {{cr.odims}}.H pixel_group ;;
    {% if stride == 2 %}ADD LR4 LR4 {{cr.rowstep}} ;;{% endif %}
    INC LR2 {{stride}} ; ADD LR4 LR4 {{cr.rowstep}} ;;
    BLT.S LR2 {{cr.odims}}.L row ;;
    HALT ;;
