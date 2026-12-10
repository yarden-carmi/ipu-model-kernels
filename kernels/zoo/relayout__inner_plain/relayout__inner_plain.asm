    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR13 CR0 ; DEC LR2 1 ;;
batch:
    SET LR3 LR1 ; SET LR11 CR0 ;;
height:
    SET LR4 LR3 ;;
    {% if (in0_d2 + 127) // 128 > 32 %}
    SET LR10 CR0 ;;
chunk:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR10 1 ; BLT.S LR10 {{ cr.chunks }} chunk ;;
    {% endif %}
    {% if (in0_d2 + 127) // 128 <= 32 %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    {% for i in range((in0_d2 + 127) // 128) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST{% if not loop.last %} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1{% endif %} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.tail if loop.last else cr.active) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1{% if loop.last %} ; ADD LR3 LR3 {{ cr.source_step }} ; INC LR11 1 ; BLT.S LR11 {{ cr.height }} height{% endif %} ;;
    {% endfor %}
    {% else %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; ADD LR3 LR3 {{ cr.source_step }} ; INC LR11 1 ; BLT.S LR11 {{ cr.height }} height ;;
    {% endif %}
    ADD LR1 LR1 {{ cr.batch_step }} ; INC LR13 1 ; BLT.S LR13 {{ cr.batches }} batch ;;
    HALT ;;
