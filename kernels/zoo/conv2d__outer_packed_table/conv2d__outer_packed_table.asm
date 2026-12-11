{% set ip = [1, 128 // cin] | max %}
{% set op = [1, 128 // cout] | max %}
{% set ib = (cin + 127) // 128 %}
{% set ob = (cout + 127) // 128 %}
{% set dw = cin == groups == cout and (ip == 1 or cin % 16 == 0) %}
{% set digits = 3 if dw or cin <= 32 else 1 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.ds_pair ~ '.L' %}
{% set samples = 16 %}
{# Two 64-channel vectors fill each row. With stride two, the input
   half for each tap is fixed; no quotient/remainder is needed. The
   width guard excludes a partial output pair or a right padding tap. #}
{% set paired = dw and 2 * cin == 128 and stride == 2 and out0_d3 % 2 == 0 and in0_d3 >= 2 * out0_d3 + 1 - padding %}

{% macro paired_slot(s) %}
    ADD LR8 LR4 LR5 ; SET LR9 LR2 ; SET LR14 LR2 ;;
    INC LR14 {{kh}} {% if s and not padding %}; INC LR8 1{% endif %} ;;
paired_ky_{{s}}:
    {% if padding %}
    BLT.S LR9 CR0 paired_skip_{{s}} ;;
    BGE.S LR9 {{cr.idims}}.L paired_skip_{{s}} ;;
    {% endif %}
    SET LR11 LR8 ;;
    {% for x in range(kw) %}
    {% set delta = (2*s + x - padding) // 2 - (s if not padding else 0) %}
    {% set prev = (2*s + x - 1 - padding) // 2 - (s if not padding else 0) %}
    {% if x == 0 or delta != prev %}
    {% if delta < 0 %}
    BEQ LR5 CR0 paired_left_{{s}} ;;
    DEC LR11 1 ;;
    {% elif x > 0 %}INC LR11 1 ;;
    {% endif %}
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR13 ;;
    {% endif %}
    LD.MULT R0 LR6 {{cr.weights}} ;;
    {% for d in range(digits) %}
    MULT.RC.VV {{'LR12' if ((x - padding) % 2) != s else 'LR13'}} R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR6 1
    {% if not loop.last %}; LD.MULT R0 LR6 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    {% if delta < 0 %}
    B paired_next_x_{{s}} ;;
paired_left_{{s}}:
    INC LR6 {{digits}} ; DEC LR11 1 ;;
paired_next_x_{{s}}:
    {% endif %}
    {% endfor %}
    {% if padding %}
    B paired_next_{{s}} ;;
paired_skip_{{s}}:
    INC LR6 {{kw * digits}} ;;
paired_next_{{s}}:
    {% endif %}
    INC LR9 1 ; ADD LR8 LR8 {{cr.rowstep}} ;;
    BLT.S LR9 LR14 paired_ky_{{s}} ;;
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
row:
    SET LR3 CR0 ;;
    {% if paired %}SET LR5 CR0 ;;{% endif %}
pixel_group:
    {% if not paired %}SET LR5 CR0 ;{% endif %} SET LR6 CR0 ;;
    INC LR6 4 ;;
block:
    SET LR7 CR0 ; LD.MULT R0 LR6 {{cr.weights}} ;;
    {% for d in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
    ; INC LR6 1 {% if not loop.last %}; LD.MULT R0 LR6 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    {% if paired %}
    {# Load into cyclic slot 1. Shift by +64 for the first output half,
       or -64 for the second. Slot-specific weights zero the other half. #}
    SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR12 192 ; INC LR13 128 ;;
    {{paired_slot(0)}}
    DEC LR12 128 ;;
    {{paired_slot(1)}}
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
