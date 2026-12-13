{# The heads view consumes alternating input lanes in this path. #}
{% if in0_d1 == 1 and out0_d2 == 1 and out0_d3 <= 64 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR2 1 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
special_row:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; SET LR1 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ;;
{% if out0_d3 == 32 %}
    BEQ LR3 CR0 special_even ;;
    ADDBI LRD12 64 ;;
special_even:
{% endif %}
{% for block in range(out0_d3 // 32) %}
{% for i in range(32) %}
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 7 {% if block != 0 or i != 0 %}; ADDBI LRD12 2 ; ADDBI LRD14 1 ; INC LR1 1{% endif %} ;;
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% if out0_d3 == 32 %}
    INC LR3 1 ; BLT.S LR3 CR1 special_next ;;
    SET LR3 CR0 ; INC LR4 1 ;;
special_next:
{% else %}
    INC LR4 1 ;;
{% endif %}
    INC LR5 1 ; BLT.S LR5 {{ cr.heads }} special_row ;;
    HALT ;;
{% elif out0_d3 == 32 and in0_d1 <= 128 and out0_d2 <= 128 and in1_d2 == out0_d2 and out0_d0 == 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% if in0_d1 == 1 %}    INC LR0 1 ;; {% endif %}
    SET LR4 CR0 ; SET LR3 CR0 ; DEC LR2 1 ;;
fast_head:
    SET LR1 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
{% for x in range(32) %}
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR0 2 {% if not loop.last %}; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4{% endif %} ;;
{% if not loop.last %}    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;{% endif %}
{% endfor %}
    INC LR3 1 ; BLT.S LR3 {{ cr.heads }} fast_head ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% if out0_d3 == 32 and in0_d1 == 1 %}
    INC LR0 1 ;;
{% endif %}
    SET LR4 CR0 ; SET LR3 CR0 ; DEC LR2 1 ;;
head:
    SET LR5 CR0 ;;
column:
    SET LR6 LR0 ; SET LR7 LR1 ; SET LR8 CR0 ;;
segment:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR4 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR6 1 ; INC LR7 1 ;;
    INC LR8 1 ; BLT.S LR8 {{ cr.tokens }} segment ;;
    ADD LR0 LR0 {{ cr.pitch }} ; INC LR1 {{ (in1_d2 + 127) // 128 }} ; INC LR5 1 ; BLT.S LR5 {{ cr.width }} column ;;
    SET LR1 CR0 ; INC LR3 1 ; BLT.S LR3 {{ cr.heads }} head ;;
    HALT ;;
{% endif %}
