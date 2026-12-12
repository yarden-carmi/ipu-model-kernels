{# Gather each packed group from the row-aligned input. The writer's padded
   rows and reader's packed groups require crossing feature boundaries. #}
{% macro group(n, label) %}
    SET LR4 CR0 ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
{{label}}_feature:
    SET LR3 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    DEC LR3 1 ;;
{{label}}_element:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR3 1 ; INC LR5 1 ; INC LR8 1 ; BLT.S LR8 {{cr.store_threshold}} {{label}}_no_store ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; SET LR8 CR0 ;;
    DEC LR8 1 ; INC LR2 1 ;;
{{label}}_no_store:
    BLT.S LR5 LR14 {{label}}_not_end ;;
    INC LR1 1 ; INC LR4 1 ;;
    BLT.S LR4 {{cr.full_count if n == 1024 else cr.partial_count}} {{label}}_feature ;;
{% if (n * in0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ;;
{% endif %}
{% if ((1024 * in0_d2 + 127) // 128) > ((n * in0_d2 + 127) // 128) %}
    SET LR9 CR0 ; DEC LR2 1 ;;
{{label}}_zero:
    MULT.EE LR0 CR0 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR9 1 ; BLT.S LR9 {{cr.skip_minus_one}} {{label}}_zero ;;
    INC LR2 1 ;;
{% endif %}
    BEQ CR0 CR0 {{label}}_done ;;
{{label}}_not_end:
    BLT.S LR3 LR15 {{label}}_element ;;
    SET LR3 CR0 ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    DEC LR3 1 ;;
    BEQ CR0 CR0 {{label}}_element ;;
{{label}}_done:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ;;
batch:
{% if in0_d1 // 1024 %}
    SET LR7 CR0 ;;
groups:
    {{group(1024, 'full')}}
    INC LR7 1 ;;
    BLT.S LR7 {{cr.groups}} groups ;;
{% endif %}
{% if in0_d1 % 1024 %}
    {{group(in0_d1 % 1024, 'partial')}}
{% endif %}
    INC LR6 1 ;;
    BLT.S LR6 LR12 batch ;;
    HALT ;;
