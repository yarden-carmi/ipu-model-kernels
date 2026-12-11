{# Unpack adjacent spatial positions from channel lanes. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR2 1 ; DEC LR1 1 ;;
{% if in0_d1 <= 128 %}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR11 CR0 ;;
row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
slot:
    {% if in0_d1 % 16 == 0 %}
    MULT.RC.VE LR11 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {% else %}
    SET LR4 {{ cr.idx_lo }} ; SET LR5 {{ cr.idx_hi }} ; SET LR6 {{ cr.idx_lo }} ;;
    SET LR7 {{ cr.idx_hi }} ; ADDB LRD4 LR11 ;;
    {% for i in range((in0_d1 + 7) // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if i %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
    {% endfor %}
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_channels }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR8 1 ; INC LR9 1 ;;
    BEQ LR8 {{ cr.width_limit }} next_width ;;
    {% if 128 // in0_d1 > 1 %}
    ADD LR11 LR11 {{ cr.channel_replicated }} ;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.source_pack }} slot ;;
    {% endif %}
    SET LR3 CR0 ; SET LR11 CR0 ; B row ;;
next_width:
    SET LR8 CR0 ; SET LR3 CR0 ; SET LR11 CR0 ;;
    BLT.S LR9 {{ cr.plane_elements }} row ;;
{% else %}
copy:
    SET LR8 CR0 ;;
chunk:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.channel_chunks }} full_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_channels }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.plane_elements }} copy ;;
    B finish ;;
full_chunk:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; B chunk ;;
{% endif %}
finish:
    HALT ;;
