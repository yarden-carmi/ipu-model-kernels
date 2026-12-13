{# Convert the neighbour's plain lane rows into pairs of packed rows. #}
{% if in0_d1 % 128 == 0 and in0_d2 % 2 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
copy:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{cr.rows}} copy ;;
{% else %}
{% macro slot(tag) %}
    SET LR4 CR0 ; SET LR6 CR0 ;;
    LD.MULT R0 LR1 {{cr.in0}} ;;
{{tag}}_element:
    MULT.EE LR4 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; LD.MULT R0 LR1 {{cr.in0}} ; INC LR5 1 ; INC LR6 1 ;;
    INC LR4 1 ;;
    BLT.S LR4 LR10 {{tag}}_input_ok ;;
    SET LR4 CR0 ; INC LR1 1 ;;
    LD.MULT R0 LR1 {{cr.in0}} ;;
{{tag}}_input_ok:
    BLT.S LR5 LR11 {{tag}}_output_ok ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
{{tag}}_output_ok:
    BLT.S LR6 {{cr.elements}} {{tag}}_element ;;
{% if in0_d1 % 128 %}
    INC LR1 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR10 128 ; INC LR11 127 ; SET LR12 CR0 ;;
batch:
    SET LR9 CR0 ;;
{% if in0_d2 // 2 %}
group:
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
    {{slot('first')}}
    {{slot('second')}}
{% if (2 * in0_d1) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
    INC LR9 1 ; BLT.S LR9 {{cr.groups}} group ;;
{% endif %}
{% if in0_d2 % 2 %}
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
    {{slot('odd')}}
{% if in0_d1 % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.oddds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% if ((2 * in0_d1 + 127) // 128) > ((in0_d1 + 127) // 128) %}
    SET LR7 CR0 ;;
odd_pad:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.oddds}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR7 1 ; BLT.S LR7 {{cr.singleskip}} odd_pad ;;
{% endif %}
{% endif %}
    INC LR12 1 ; BLT.S LR12 {{cr.batches}} batch ;;
{% endif %}
    HALT ;;
