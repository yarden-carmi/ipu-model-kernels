    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ;;
    DEC LR8 1 ; INC LR9 1 ;;
channel:
    SET LR6 CR0 ; SET LR3 LR8 ;;
    SET LR1 LR5 ; SET LR2 CR0 ; LD.MULT R0 LR5 {{ cr.in2 }} ;;
{% for block in range(4) %}
{% if block == 0 %}feature:{% else %}loop{{ block }}:{% endif %}
    MULT.EE LR6 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in2 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; INC LR1 2 ; INC LR2 1 ; INC LR3 1 ; LD.MULT R0 LR1 {{ cr.in2 }} ; BLT.S LR2 {{ cr.limit_last }} {% if block == 0 %}feature{% else %}loop{{ block }}{% endif %} ;;
{% if block == 3 %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; INC LR3 1 ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR3 {{ cr.one }}.L ; ADD LR7 LR4 {{ cr.out_replica }} ; SET LR3 LR8 ; SET LR2 CR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endif %}
{% if block != 3 %}
    # The last gather also commits the first replica.
    MULT.EE LR6 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in2 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; INC LR1 2 ; INC LR3 1 ; LD.MULT R0 LR1 {{ cr.in2 }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 {% if block != 3 %}; ADD LR7 LR4 {{ cr.out_replica }} ; INC LR4 1 ; SET LR2 CR0{% else %}; INC LR4 1 ; SET LR1 LR5 ; INC LR6 1 ; LD.MULT R0 LR5 {{ cr.in2 }} ; BLT.S LR6 {{ cr.features_limit }} feature{% endif %} ;;
{% endfor %}
    ADD LR4 LR4 {{ cr.out_replica }} ; INC LR5 1 ; BLT.S LR5 LR9 channel ;;
    HALT ;;
