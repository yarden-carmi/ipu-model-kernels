{% if in0_d3 % 128 == 0 and in0_d2 % 2 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; LD.MULT R0 LR1 {{cr.in0}} ;;
copy:
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR2 {{cr.rows}} copy ;;
{% else %}
{% macro item(label) %}
    SET LR4 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    DEC LR5 1 ;;
{{label}}:
    MULT.EE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR3 {{cr.full}}.H ; INC LR3 1 ; INC LR4 1 ; INC LR5 1 ; BLT.S LR3 LR12 {{label}}_notfull ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{{label}}_notfull:
    BLT.S LR5 LR14 {{label}}_same ;;
    SET LR5 CR0 ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    DEC LR5 1 ;;
{{label}}_same:
    BLT.S LR4 {{cr.width}} {{label}} ;;
{% if in0_d3 % 128 %}
    INC LR1 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR8 CR0 ; SET LR14 CR0 ;;
    INC LR14 127 ; DEC LR2 1 ;;
    SET LR12 CR0 ;;
    INC LR12 126 ;;
plane:
    SET LR9 CR0 ;;
group:
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
    {{item('first')}}
{% if in0_d2 % 2 %}
    BLT.S LR9 {{cr.groups}} second_row ;;
    BEQ CR0 CR0 final_single ;;
second_row:
{% endif %}
    {{item('second')}}
{% if (2 * in0_d3) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
    INC LR9 1 ; BLT.S LR9 {{cr.groups}} group ;;
{% if in0_d2 % 2 %}
    BEQ CR0 CR0 plane_end ;;
final_single:
{% if in0_d3 % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% if (2 * in0_d3 + 127) // 128 > (in0_d3 + 127) // 128 %}
    SET LR7 CR0 ;;
zero_padding:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR7 1 ; BLT.S LR7 {{cr.padding}} zero_padding ;;
{% endif %}
plane_end:
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{cr.planes}} plane ;;
{% endif %}
    HALT ;;
