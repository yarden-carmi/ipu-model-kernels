    SET LR2 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    DEC LR2 1 ; SET LR0 CR0 ;;
token:
    SET LR1 LR6 ; SET LR5 CR0 ; LD.MULT R0 LR3 {{ cr.in1 }} ; ADD LR6 LR6 {{ cr.pitch }} ;;
{% if out0_d3 == 32 %}
{% for h in range(out0_d1) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR4 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ; ADDBI LRD12 {{ 1 + (h % 2) * 64 }} ;;
{% for x in range(32) %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 7 {% if not loop.first %}; INC LR4 1 ; ADDBI LRD12 2 ; ADDBI LRD14 1{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if h % 2 == 1 %}; INC LR1 1{% endif %} ;;
{% endfor %}
{% elif out0_d3 == 128 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% for h in range(out0_d1) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if not loop.last %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
{% endfor %}
{% else %}
{% for h in range(out0_d1) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR5 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% set step = 64 if out0_d3 == 32 else out0_d3 %}
    {% if ((h + 1) * step) % 128 == 0 %}INC LR1 1 ; {% if out0_d3 == 32 %}SET LR5 {{ cr.offset32 }}{% else %}SET LR5 CR0{% endif %}{% else %}INC LR5 {{ step }}{% endif %} ;;
{% endfor %}
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.tokens }} token ;;
    HALT ;;
