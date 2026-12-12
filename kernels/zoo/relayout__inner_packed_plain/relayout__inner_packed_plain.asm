{# Walk logical pixels, carrying the position through the nine-row input groups. #}
{% macro group(rows, ds, tag) %}
    SET LR6 CR0 ;;
row_{{tag}}:
    SET LR4 CR0 ;;
pixel_{{tag}}:
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.EE LR2 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR3 {{cr.one}}.L ; INC LR4 1 ;;
    INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR2 LR12 input_ok_{{tag}} ;;
    SET LR2 CR0 ; INC LR1 1 ;;
input_ok_{{tag}}:
    BLT.S LR3 LR12 output_ok_{{tag}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR9 ; INC LR9 1 ; SET LR3 CR0 ;;
output_ok_{{tag}}:
    BLT.S LR4 {{cr.width}} pixel_{{tag}} ;;
    INC LR7 1 ;;
    BLT.S LR7 LR11 input_group_ok_{{tag}} ;;
    SET LR7 CR0 ; SET LR2 CR0 ; ADD LR1 LR1 {{cr.input_skip}} ;;
input_group_ok_{{tag}}:
    INC LR6 1 ;;
    BLT.S LR6 {{rows}} row_{{tag}} ;;
{% if ds %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR9 ; INC LR9 1 ; SET LR3 CR0 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR9 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    DEC LR9 1 ;;
    INC LR11 9 ; INC LR12 128 ;;
plane:
    SET LR1 LR14 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR7 CR0 ;;
{% if in0_d2 // 4 %}
    SET LR10 CR0 ;;
groups:
    SET LR13 CR0 ;; INC LR13 4 ;;
    {{group('LR13', cr.group_ds if (4 * in0_d3) % 128 else None, 'full')}}
    INC LR10 1 ;;
    BLT.S LR10 {{cr.groups}} groups ;;
{% endif %}
{% if in0_d2 % 4 %}
    SET LR13 CR0 ;; INC LR13 {{in0_d2 % 4}} ;;
    {{group('LR13', cr.remainder_ds if ((in0_d2 % 4) * in0_d3) % 128 else None, 'tail')}}
{% endif %}
    ADD LR14 LR14 {{cr.plane_stride}} ; INC LR15 1 ;;
    BLT.S LR15 {{cr.planes}} plane ;;
    HALT ;;
