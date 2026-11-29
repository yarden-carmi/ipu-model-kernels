{# The output packs the four heads together for each of 32 columns.
   Each dot product is reduced into its interleaved output slot. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR13 128 ; INC LR15 192 ;;
group:
    SET LR4 {{ cr.rows }} ;;
row:
{% for i in range(2) %}
    SET LR10 LR0 ; SET LR11 CR0 ;;
    INC LR10 {{ i }} ; INC LR11 {{ i }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR13 ;;
    MULT.RC.VE LR15 CR1 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_in0 }}.L {{ cr.tmp }} LR11 ;;
{% endfor %}
    SET LR7 LR6 ; SET LR5 {{ cr.tiles }} ;;
tile:
{% macro head(h) %}
    SET LR10 LR0 ; SET LR8 LR7 ;;
{% if h >= 2 %}
    INC LR10 1 ; INC LR8 1 ;;
{% endif %}
{% if h % 2 %}
    SET LR10 CR0 ;;
    INC LR10 {{ h // 2 }} ;;
    LD.MULT R0 LR10 {{ cr.tmp }} ;;
{% else %}
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
{% endif %}
    SET LR11 CR0 ; SET LR12 CR0 ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR13 ;;
    INC LR11 {{ h }} ; INC LR12 {{ h + 116 }} ;;
    DEC LR11 4 ;;
head_{{ h }}_column:
    MULT.RC.VV {% if h % 2 %}LR15{% else %}LR13{% endif %} R0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.ds }}.H ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR13 ; INC LR8 2 ; INC LR11 4 ; BLT.S LR11 LR12 head_{{ h }}_column ;;
    MULT.RC.VV {% if h % 2 %}LR15{% else %}LR13{% endif %} R0 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.ds }}.H ; INC LR11 4 ;;
{% endmacro %}
{% for h in range(4) %}{{ head(h) }}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR7 64 ;;
    INC LR2 1 ; DEC LR5 1 ; BGT.S LR5 CR1 tile ;;
    INC LR0 2 ; DEC LR4 1 ; BGT.S LR4 CR1 row ;;
    ADD LR6 LR6 {{ cr.bgap }} ; DEC LR3 1 ; BGT.S LR3 CR1 group ;;
    HALT ;;
