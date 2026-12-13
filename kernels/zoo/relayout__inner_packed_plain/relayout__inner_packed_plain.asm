{# Packed input and plain output are fixed by the neighbouring kernels. #}
{% if in0_d2 % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR2 1 ;;
copy_batch:
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
copy:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{cr.rows}} copy ;;
    SET LR3 CR0 ; ADD LR1 LR1 {{cr.padrows}} ; INC LR4 1 ; BLT.S LR4 {{cr.batches}} copy_batch ;;
{% elif in0_d1 == 1 and in0_d2 <= 4096 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR4 CR0 ;;
single_batch:
{% for r in range(in0_d2 // 128) %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endfor %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.H {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    ADD LR1 LR1 {{cr.singleskip}} ; INC LR4 1 ; BLT.S LR4 {{cr.batches}} single_batch ;;
{% else %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ; SET LR12 CR0 ;;
    INC LR10 128 ; SET LR13 CR0 ;;
    INC LR13 127 ;;
batch:
    SET LR9 CR0 ;;
group:
    SET LR3 LR8 ; SET LR4 CR0 ; SET LR6 CR0 ;;
{% macro item(n, label) %}
    SET LR7 CR0 ;;
{{label}}_item:
    SET LR5 CR0 ; SET LR11 CR0 ;;
{{label}}_element:
    LD.MULT R0 LR3 {{cr.in0}} ;;
    MULT.EE LR4 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ;;
    INC LR4 1 ; INC LR11 1 ;;
    BLT.S LR4 LR10 {{label}}_lane_ok ;;
    SET LR4 CR0 ; INC LR3 1 ;;
{{label}}_lane_ok:
    INC LR5 1 ; BLT.S LR5 LR13 {{label}}_out_ok ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
{{label}}_out_ok:
    BLT.S LR11 {{cr.elements}} {{label}}_element ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% if n > 1 %}
    INC LR7 1 ; BLT.S LR7 LR6 {{label}}_item ;;
{% endif %}
{% endmacro %}
{% if in0_d1 // 16 %}
    INC LR6 15 ;;
    {{item(16, 'full')}}
    ADD LR8 LR8 {{cr.groupstride}} ; INC LR9 1 ; BLT.S LR9 {{cr.groups}} group ;;
{% endif %}
{% if in0_d1 % 16 %}
    SET LR3 LR8 ; SET LR4 CR0 ; SET LR6 CR0 ;;
{% if in0_d1 % 16 > 1 %}    INC LR6 {{in0_d1 % 16 - 1}} ;;{% endif %}
    {{item(in0_d1 % 16, 'tail')}}
    ADD LR8 LR8 {{cr.groupstride}} ;;
{% endif %}
    INC LR12 1 ; BLT.S LR12 {{cr.batches}} batch ;;
{% endif %}
    HALT ;;
