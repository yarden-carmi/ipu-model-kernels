    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR8 CR0 ;;
    INC LR8 1 ;;
channel:
    SET LR6 CR0 ;;
feature:
{% for block in range(4) %}
    SET LR1 LR5 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 {% if block == 0 %}; LD.MULT R0 LR1 {{ cr.in2 }}{% endif %} ;;
{% for step in range(block * 2) %}
    INC LR1 128 {% if loop.last %}; LD.MULT R0 LR1 {{ cr.in2 }}{% endif %} ;;
{% endfor %}
loop{{ block }}:
    MULT.EE LR6 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in2 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; INC LR1 2 ; INC LR2 1 ; INC LR3 1 ; LD.MULT R0 LR1 {{ cr.in2 }} ; BLT.S LR2 {{ cr.limit_last if block == 3 else cr.limit_full }} loop{{ block }} ;;
{% if block == 3 %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; INC LR3 1 ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR3 {{ cr.one }}.L ;;
{% endif %}
    ADD LR7 LR4 {{ cr.out_replica }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR4 1 ;;
{% endfor %}
    INC LR6 1 ; BLT.S LR6 {{ cr.features_limit }} feature ;;
    ADD LR4 LR4 {{ cr.out_replica }} ; INC LR5 1 ; BLT.S LR5 LR8 channel ;;
    HALT ;;
