{# Both neighbours use the same row order and lane axis. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ;;
rows:
{% if (in0_d2 + 127) // 128 <= 32 %}
{% for chunk in range((in0_d2 + 127) // 128) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.tail if loop.last else cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if loop.last else cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 {% if loop.last %}; INC LR3 1 ; BLT.S LR3 {{ cr.limit }} rows{% endif %} ;;
{% endfor %}
{% else %}
    SET LR4 CR0 ;;
chunks:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BLT.S LR4 {{ cr.chunk_limit }} chunks ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BLT.S LR3 {{ cr.limit }} rows ;;
{% endif %}
    HALT ;;
