{% macro gather(last) %}
    MULT.VE LR9 CR1 0 LR9 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; ADD LR4 LR4 {{ cr.in0_d1 }} {% if not last %}; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %} ;;
    ADDBI LRD2 1 ;;
{% endmacro %}
outer:
    SET LR7 CR0 ;;
middle:
    SET LR6 CR0 ; SET LR4 LR7 ;;
inner:
    SET LR2 CR0 ; SET LR3 CR0 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% for i in range(in0_d0) %}
    {{ gather(i == in0_d0 - 1) }}
{% endfor %}
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR9 CR1 0 LR9 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.zcount }} inner ;;
    INC LR7 1 ; BLT.S LR7 {{ cr.ylimit }} middle ;;
    ADDBI LRD0 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.xlimit }} outer ;;
    HALT ;;
