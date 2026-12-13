    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ;;
{% if out0_d3 <= 32 %}
    DEC LR1 2 ;;
{% endif %}
{% if in0_d1 == 1 %}
    INC LR1 1 ;;
{% endif %}
    DEC LR2 1 ;;
head:
{% if out0_d3 <= 32 %}
    SET LR3 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 2 ;;
    DEC LR3 1 ;;
{% for column in range(out0_d3) %}
    LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; INC LR3 1 {% if not loop.first %}; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1{% endif %} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST {% if not loop.last %}; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 2{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR4 1 ;;
{% else %}
    SET LR3 CR0 ; SET LR5 CR0 ;;
column:
    LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 2 ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.lastlane }} column ;;
    INC LR4 1 ;;
{% endif %}
    BLT.S LR4 LR12 head ;;
    HALT ;;
