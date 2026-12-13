    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ; SET LR11 CR0 ;;
batch:
    SET LR9 CR0 ;;
column:
    SET LR3 LR8 ; SET LR12 CR0 ;;
{% macro block(label, n, ds) %}
    SET LR5 CR0 ; LD.MULT R0 LR3 {{cr.in0}} ;;
    DEC LR5 1 ;;
{{label}}:
    MULT.EE LR10 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR3 LR3 {{cr.inputstep}} ; INC LR5 1 ; BLT.S LR5 {{n}} {{label}}{% if in0_d1 != 1 %} ; LD.MULT R0 LR3 {{cr.in0}}{% endif %} ;;
{% if label == 'full_channel' %}
    MULT.EE LR10 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ; ADD LR3 LR3 {{cr.inputstep}} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endmacro %}
{% if in0_d1 // 128 %}
full_block:
    {{block('full_channel', cr.laneend ~ '.H', cr.full ~ '.L')}}
    INC LR12 1 ; BLT.S LR12 {{cr.blocks}} full_block ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{block('tail_channel', cr.taillimit, cr.tail ~ '.L')}}
{% endif %}
    INC LR9 1 ; INC LR10 1 ;;
    BLT.S LR10 {{cr.laneend}}.L lane_ok ;;
    SET LR10 CR0 ; INC LR8 1 ;;
lane_ok:
    BLT.S LR9 {{cr.width}} column ;;
    ADD LR8 LR8 {{cr.batchrest}} ; SET LR10 CR0 ; INC LR11 1 ; BLT.S LR11 {{cr.batches}} batch ;;
    HALT ;;
