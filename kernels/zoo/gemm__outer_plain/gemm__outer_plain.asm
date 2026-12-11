{# Dot channel rows and collect spatial positions directly into output rows. #}
{% set f = cr.full ~ '.L' %}
{% macro clear() %}
    LD.MULT R0 LR2 {{cr.w}} ;;
    MULT.VE LR0 CR0 0 LR0 {{f}} {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ;;
    SET LR14 CR0 ; SET LR15 CR0 ;;
batch:
    SET LR2 CR0 ; SET LR12 CR0 ;;
channel:
    SET LR11 CR0 ; SET LR13 LR14 ;;
group:
    SET LR6 CR0 ; {{clear()}}
    {% for x in range(4) %}
    {% if x %}INC LR13 {{(in0_d1 + 127)//128}} ;;{% endif %}
    {% if x %}INC LR11 1 ;; BGE.S LR11 {{cr.width}} group_end ;;{% endif %}
    SET LR7 LR13 ; SET LR8 CR0 ;;
height_{{x}}:
    {% if bias %}
    SET LR3 LR2 ; LD.MULT R0 LR3 {{cr.w}} ;;
    MULT.VE LR0 CR1 0 LR0 {{f}} {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.one}}.L ; INC LR3 1 ; LD.MULT R0 LR3 {{cr.w}} ;;
    MULT.VE LR0 CR1 0 LR0 {{f}} {{cr.qf_in0}}.L ; AGG.SUM LR6 {{cr.one}}.L ; INC LR3 1 ; SET LR4 LR7 ;;
    {% else %}
    SET LR3 LR2 ; SET LR4 LR7 ;;
    INC LR3 2 ;;
    {% endif %}
    {% for c in range((k+127)//128) %}
    LD.MULT.CYCLIC LR4 {{cr.in0}} LR0 ;;
    LD.MULT R0 LR3 {{cr.w}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{f}} {{cr.qf_in0}}.L ; AGG.SUM{% if not bias and loop.first %}.FIRST{% endif %} LR6 {{f}} ; INC LR3 1 ; LD.MULT R0 LR3 {{cr.w}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{f}} {{cr.qf_in0}}.L ; AGG.SUM LR6 {{f}} ; INC LR3 1 ; INC LR4 1 ;;
    {% endfor %}
    INC LR6 1 ; INC LR8 1 ; ADD LR7 LR7 {{cr.rowstep}} ;;
    BLT.S LR6 LR10 no_store_{{x}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{f}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; SET LR6 CR0 ;;
    {{clear()}}
no_store_{{x}}:
    BLT.S LR8 {{cr.height}} height_{{x}} ;;
    {% endfor %}
    INC LR11 1 ;;
group_end:
    BEQ LR6 CR0 group_stored ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{f}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
group_stored:
    INC LR13 {{(in0_d1 + 127)//128}} ;;
    BLT.S LR11 {{cr.width}} group ;;
    ADD LR2 LR2 {{cr.weightstep}} ; INC LR12 1 ;;
    BLT.S LR12 {{cr.channels}} channel ;;
    ADD LR14 LR14 {{cr.batch_stride}} ; INC LR15 1 ;;
    BLT.S LR15 {{cr.batches}} batch ;;
    HALT ;;
