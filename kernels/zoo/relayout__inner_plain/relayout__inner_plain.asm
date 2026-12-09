    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% if in0_d2 % 128 == 0 %}
copy:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_row }} copy ;;
{% else %}
item:
{% if (in0_d2 + 127) // 128 > 32 %}
    SET LR4 CR0 ;;
full_chunks:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR4 1 ; BLT.S LR4 {{ cr.full_chunk_limit }} full_chunks ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.copy_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR3 1 ; BLT.S LR3 {{ cr.item_last }} item ;;
{% else %}
{% for chunk in range((in0_d2 + 127) // 128) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.copy_tail if loop.last else cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if loop.last %}; INC LR3 1 ; BLT.S LR3 {{ cr.item_last }} item{% endif %} ;;
{% endfor %}
{% endif %}
{% endif %}
    HALT ;;
