{% set pack = 1 + ([in0_d2, [1, 128 // in0_d3] | max] | min - 1) * (1 - [1, in0_d2 % ([in0_d2, [1, 128 // in0_d3] | max] | min)] | min) %}
{% set span = pack * in0_d3 %}
{% set gr = (span + 127) // 128 %}
{% set hc = (in1_d1 + 127) // 128 %}
{% set wc = (out0_d1 + 127) // 128 %}
{% set wt = (out0_d1 - 1) % 128 + 1 %}
{% set full = cr.full ~ '.L' %}
{% set qx = cr.qf_in0 ~ '.L' %}
{% set qy = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set wide = cr.inf_mask ~ '.H' %}
{% macro num(reg, n) %}
    SET {{reg}} CR0 ;;
{% for shift in [28,21,14,7,0] %}
{% if n >= 2 ** (shift + 7) %}
{% for bit in range(7) %}
    ADD {{reg}} {{reg}} {{reg}} ;;
{% endfor %}
{% endif %}
{% if (n // (2 ** shift)) % 128 %}
    INC {{reg}} {{(n // (2 ** shift)) % 128}} ;;
{% endif %}
{% endfor %}
{% endmacro %}
{# Form one comparison before rearranging it: no mixed-scale input row is
   requantized. LR11 is the flat x index, LR12 the y column. #}
{% macro compare(tag, width, ds) %}
{% if out0_d2 % span == 0 and span <= 128 %}
    SET LR10 LR2 ; SET LR11 CR0 ; SET LR12 LR4 ;;
    SET LR14 CR0 ;;
{% for bit in range(((elements - 1) // span).bit_length() - 1, -1, -1) %}
    {{num('LR6', span * (2 ** bit))}}
    BLT.S LR10 LR6 {{tag}}_initial_{{bit}} ;;
    SUB LR10 LR10 LR6 ;;
    {{num('LR6', 2 ** bit)}}
    ADD LR11 LR11 LR6 ;;
{{tag}}_initial_{{bit}}:
{% endfor %}
    SET LR6 CR0 ;;
{{tag}}_element:
    SET LR5 LR11 ;;
{% else %}
    SET LR11 LR2 ; SET LR12 LR4 ; SET LR14 CR0 ;;
{{tag}}_element:
    SET LR10 LR11 ; SET LR5 CR0 ;;
{% for bit in range(((elements - 1) // span).bit_length() - 1, -1, -1) %}
    {{num('LR6', span * (2 ** bit))}}
    BLT.S LR10 LR6 {{tag}}_group_{{bit}} ;;
    SUB LR10 LR10 LR6 ;;
    {{num('LR6', gr * (2 ** bit))}}
    ADD LR5 LR5 LR6 ;;
{{tag}}_group_{{bit}}:
{% endfor %}
    SET LR6 CR0 ;;
{{tag}}_group_done:
    BLT.S LR10 {{cr.full}}.H {{tag}}_x_ready ;;
    SUB LR10 LR10 {{cr.full}}.H ; INC LR5 1 ; B {{tag}}_group_done ;;
{{tag}}_x_ready:
{% endif %}
    SET LR7 LR3 ; SET LR6 CR0 ;;
{% if out0_d0 > 1 %}
    SET LR8 LR2 ;;
{% for bit in range((out0_d0 - 1).bit_length() - 1, -1, -1) %}
    {{num('LR9', out0_d1 * out0_d2 * (2 ** bit))}}
    BLT.S LR8 LR9 {{tag}}_batch_offset_{{bit}} ;;
    SUB LR8 LR8 LR9 ;;
    {{num('LR9', hc * in1_d2 * (2 ** bit))}}
    ADD LR6 LR6 LR9 ;;
{{tag}}_batch_offset_{{bit}}:
{% endfor %}
    SET LR9 CR0 ;;
{% endif %}
    {{num('LR8', in1_d1)}}
    {{num('LR9', hc * in1_d2)}}
{{tag}}_batch:
    BLT.S LR7 LR8 {{tag}}_height ;;
    SUB LR7 LR7 LR8 ; ADD LR6 LR6 LR9 ; B {{tag}}_batch ;;
{{tag}}_height:
    BLT.S LR7 {{cr.full}}.H {{tag}}_height_done ;;
    SUB LR7 LR7 {{cr.full}}.H ; INC LR6 1 ; B {{tag}}_height ;;
{{tag}}_height_done:
{% for bit in range(hc.bit_length() - 1, -1, -1) %}
{% if not loop.first %}
    ADD LR8 LR8 LR8 ;;
{% else %}
    SET LR8 CR0 ;;
{% endif %}
{% if (hc // (2 ** bit)) % 2 %}
    ADD LR8 LR8 LR12 ;;
{% endif %}
{% endfor %}
    ADD LR6 LR6 LR8 ; LD.MULT R0 LR5 {{cr.in0}} ;;
    SET LR9 LR6 ;;
    MULT.EE LR10 {{cr.pregain}} 0 LR0 {{full}} {{qx}} ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{cr.in1}} ;;
    MULT.EE LR7 {{cr.pregain}} 0 LR0 {{full}} {{qy}} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{full}} {{wide}} {{cr.gate}} LR0 ;;
    LD.MULT R0 LR0 {{cr.gate}} ;;
    MULT.VE LR0 {{cr.gain}} 0 LR0 {{full}} {{wide}} ; ACC.ADD.FIRST ; SET LR6 CR1 ;;
    INC LR6 2 ; LD.MULT R0 LR6 {{cr.gate}} ;;
    MULT.EE LR0 CR1 0 LR0 {{full}} {{qx}} ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{full}} {{qx}} {{cr.gate}} LR0 ; LD.MULT R0 LR5 {{cr.in0}} ;;
    MULT.EE LR10 {{cr.pregain}} 0 LR0 {{full}} {{qx}} ; ACC.SUB.FIRST ; LD.MULT R0 LR9 {{cr.in1}} ;;
    MULT.EE LR7 {{cr.pregain}} 0 LR0 {{full}} {{qy}} ; ACC.ADD ; SET LR8 CR1 ; ACTIVATE.QUANTIZE identity {{full}} {{wide}} {{cr.gate}} LR8 ;;
    LD.MULT R0 LR8 {{cr.gate}} ;;
    MULT.VE LR0 {{cr.gain}} 0 LR0 {{full}} {{wide}} ; ACC.ADD.FIRST ; SET LR6 CR1 ;;
    INC LR6 2 ; LD.MULT R0 LR6 {{cr.gate}} ;;
    MULT.EE LR0 CR1 0 LR0 {{full}} {{qx}} ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{full}} {{qx}} {{cr.gate}} LR8 ;;
    SET LR5 CR1 ; LD.MULT.CYCLIC LR0 {{cr.gate}} LR0 ;;
    INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qx}} ; ACC.SUB.FIRST ; LD.MULT.CYCLIC LR8 {{cr.gate}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qx}} ; ACC.SUB ; LD.MULT R0 LR5 {{cr.gate}} ;;
    ADD LR5 LR14 CR1 ;;
    INC LR5 1 ; MULT.EE LR0 CR1 0 LR0 {{full}} {{qx}} ; ACC.ADD ; SET LR6 CR0 ;;
    INC LR6 127 ; MULT.EE LR0 CR1 0 LR0 {{full}} {{qx}} ; AGG.SUM LR6 {{cr.tail}}.H ; ACTIVATE.QUANTIZE relu {{full}} {{qx}} {{cr.yrow}} LR5 ;;
{% if out0_d2 % span == 0 and span <= 128 %}
    {{num('LR8', out0_d2 // span)}}
{% else %}
    {{num('LR8', out0_d2)}}
{% endif %}
    ADD LR11 LR11 LR8 ; INC LR3 1 ; INC LR14 1 ;;
    SET LR8 LR15 ;;
    BLT.S LR14 LR8 {{tag}}_element ;;
{% if out0_d2 % span == 0 and span <= 128 %}
    {{num('LR8', out0_d2)}}
    SET LR6 CR0 ;;
{% for bit in range(out0_d2.bit_length() - 1, -1, -1) %}
{% if not loop.first %}    ADD LR6 LR6 LR6 ;;{% endif %}
{% if (out0_d2 // (2 ** bit)) % 2 %}    ADD LR6 LR6 LR15 ;;{% endif %}
{% endfor %}
    ADD LR2 LR2 LR6 ;;
{% else %}
    SET LR2 LR11 ;;
{% endif %}
    SET LR14 CR0 ;;
{{tag}}_collect:
    ADD LR5 LR14 CR1 ;;
    INC LR5 1 ; LD.MULT R0 LR5 {{cr.yrow}} ;;
    MULT.VE LR0 {{cr.sixth}} 0 LR0 {{full}} {{qx}} ; AGG.SUM.FIRST LR14 {{cr.tail}}.H ;;
    INC LR14 1 ;;
    SET LR8 LR15 ;;
    BLT.S LR14 LR8 {{tag}}_collect ;;
{% if wt != 128 %}
    {{num('LR8', 128)}}
    BLT.S LR15 LR8 {{tag}}_store_short ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.inf_mask}}.L {{qo}} {{cr.out0}} LR1 ;;
{% if wt != 128 %}
    B {{tag}}_stored ;;
{{tag}}_store_short:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{qo}} {{cr.out0}} LR1 ;;
{{tag}}_stored:
    SET LR8 CR0 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{cr.in0}} ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR1 ;;
    INC LR5 1 ;;
    MULT.VE LR0 CR0 0 LR5 {{cr.inf_mask}}.L {{qx}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{full}} {{qx}} {{cr.gate}} LR5 ;;
    LD.MULT R0 LR5 {{cr.gate}} ;;
    INC LR5 1 ; MULT.EE LR0 {{cr.sixth}} 0 LR0 {{full}} {{qx}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{full}} {{qx}} {{cr.gate}} LR5 ;;
row:
    {{num('LR15', 128)}}
{% if wt != 128 %}
    {{num('LR12', 128 * (wc - 1))}}
    BNE LR3 LR12 width_ready ;;
    {{num('LR15', wt)}}
width_ready:
    SET LR8 CR0 ;;
{% endif %}
    {{compare('full', 128, full)}}
    INC LR1 1 ; DEC LR13 1 ;;
    BEQ LR13 CR0 done ;;
    {{num('LR8', out0_d1)}}
    BLT.S LR3 LR8 row ;;
    SET LR3 CR0 ; INC LR4 1 ;;
    {{num('LR8', out0_d1 * out0_d2)}}
    SUB LR2 LR2 LR8 ;;
    INC LR2 1 ;;
    {{num('LR8', out0_d2)}}
    BLT.S LR4 LR8 row ;;
    SET LR4 CR0 ;;
    {{num('LR8', (out0_d1 - 1) * out0_d2)}}
    ADD LR2 LR2 LR8 ; B row ;;
done:
    HALT ;;
