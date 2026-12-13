    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; DEC LR2 1 ;;
head:
    SET LR3 CR0 ; SET LR6 CR0 ;;
token:
    LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; SET LR5 LR1 ; SET LR8 CR0 ;;
{% if in0_d1 == 1 %}
    INC LR5 1 ;;
{% endif %}
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if out0_d3 <= 32 %}
{% for lane in range(out0_d3) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 {% if not loop.last %}; LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 2{% endif %}{% if not loop.first %}; ADDBI LRD8 1 ; ADDBI LRD10 1{% endif %} ;;
{% endfor %}
{% else %}
lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 2 ;;
    INC LR6 1 ; ADDBI LRD8 1 ; ADDBI LRD10 1 ; BLT.S LR6 {{ cr.lastlane }} lane ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ; SET LR6 CR0 ;;
    BLT.S LR3 {{ cr.tokens }} token ;;
    ADD LR1 LR1 {{ cr.headstride }} ; INC LR4 1 ;;
    BLT.S LR4 LR12 head ;;
    HALT ;;
