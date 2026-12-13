    SET LR2 CR0 ; SET LR0 CR0 ;;
    DEC LR2 1 ;;
{% if out0_d2 == 1 and in1_d2 == 1 %}
    SET LR3 CR0 ;;
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
{% endif %}
{% for h in range(out0_d1) %}
    SET LR3 CR0 ; SET LR6 CR0 ;;
{% if out0_d3 == 32 %}
    INC LR6 {{ h // 2 }} ;;
{% else %}
    INC LR6 {{ (h * out0_d3) // 128 }} ;;
{% endif %}
token_{{ h }}:
    {% if not (out0_d2 == 1 and in1_d2 == 1) %}LD.MULT R0 LR3 {{ cr.in1 }} ; {% endif %}SET LR1 LR6 ; SET LR13 CR0 ;;
    {% if not (out0_d2 == 1 and out0_d3 == 64 and h % 2 == 1) %}LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; {% endif %}SET LR4 CR0 ; SET LR12 CR0 ; ADD LR6 LR6 {{ cr.pitch }} ;;
{% if out0_d3 == 32 %}
    SET LR14 CR0 ; SET LR15 CR0 ; ADDBI LRD12 {{ (h % 2) * 64 + (1 if in0_d1 == 1 else 0) }} ;;
{% for x in range(32) %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 7 {% if not loop.first %}; INC LR4 1 ; ADDBI LRD12 2 ; ADDBI LRD14 1{% endif %} ;;
{% endfor %}
{% else %}
    SET LR5 CR0 ;;
    INC LR5 {{ (h * out0_d3) % 128 }} ;;
    MULT.RC.VV LR5 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.tokens }} token_{{ h }} ;;
{% endfor %}
    HALT ;;
