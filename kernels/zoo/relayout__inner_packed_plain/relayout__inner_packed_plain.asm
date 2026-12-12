{% if in0_d2 % 128 == 0 and (in0_d0 == 1 or in0_d1 % 16 == 0) %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    SET LR3 CR0 ; DEC LR2 1 ;;
row:
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{cr.last_pixel}} row ;;
    HALT ;;
{% else %}
{# Packed feature boundaries can lie inside input rows; reset output lanes at each item. #}
{% macro group(count, label) %}
    SET LR8 CR0 ;;
{{label}}_feature:
    SET LR5 CR0 ;;
{{label}}_chunk:
    SET LR4 CR0 ; SET LR6 CR0 ;; DEC LR4 1 ;;
{{label}}_element:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ; INC LR5 1 ;;
    INC LR3 1 ; INC LR6 1 ; BLT.S LR3 LR13 {{label}}_no_load ;;
    SET LR3 CR0 ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ;;
{{label}}_no_load:
    BLT.S LR5 LR11 {{label}}_more ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR8 1 ;;
    BLT.S LR8 LR12 {{label}}_feature ;;
    B {{label}}_end ;;
{{label}}_more:
    BLT.S LR6 LR10 {{label}}_element ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    B {{label}}_chunk ;;
{{label}}_end:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    SET LR3 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR10 128 ; DEC LR2 1 ; SET LR13 CR0 ;;
    INC LR13 127 ;;
    {% for bit in range(in0_d2.bit_length()-1,-1,-1) %}ADD LR11 LR11 LR11 ;; {% if (in0_d2 // (2 ** bit)) % 2 %}INC LR11 1 ;;{% endif %}{% endfor %}
    SET LR7 CR0 ;;
outer:
    SET LR9 CR0 ;;
{% if in0_d1 // 16 %}
full_group:
    SET LR12 CR0 ;; INC LR12 16 ;;
    {{group(16, 'full')}}
    {% if (16 * in0_d2) % 128 %}SET LR3 CR0 ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ;;{% endif %}
    INC LR9 1 ; BLT.S LR9 {{cr.chunk_last}} full_group ;;
{% endif %}
{% if in0_d1 % 16 %}
    SET LR12 CR0 ;; INC LR12 {{in0_d1 % 16}} ;;
    {{group(in0_d1 % 16, 'partial')}}
    {% if (in0_d1 % 16 * in0_d2) % 128 %}SET LR3 CR0 ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ;;{% endif %}
    {% set skip = (16 * in0_d2 + 127) // 128 - ((in0_d1 % 16) * in0_d2 + 127) // 128 %}
    {% if skip and in0_d0 > 1 %}
    SET LR14 CR0 ;;
    {% for bit in range(skip.bit_length()-1,-1,-1) %}ADD LR14 LR14 LR14 ;; {% if (skip // (2 ** bit)) % 2 %}INC LR14 1 ;;{% endif %}{% endfor %}
    ADD LR1 LR1 LR14 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    {% endif %}
{% endif %}
    INC LR7 1 ; BLT.S LR7 {{cr.outer_last}} outer ;;
    HALT ;;
{% endif %}
