    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    DEC LR10 1 ;;
outer:
{% if (in0_d2 + 127) // 128 <= 32 %}
    SET LR1 LR8 ; SET LR12 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
fast_inner:
{% for c in range((in0_d2 + 127) // 128 - 1) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
{% endfor %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR1 LR1 {{ cr.jump }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; INC LR12 1 ; BLT.S LR12 {{ cr.inner_count }} fast_inner ;;
{% else %}
    SET LR11 LR8 ; SET LR12 CR0 ;;
inner:
    SET LR1 LR11 ; SET LR3 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if in0_d2 > 128 %}
chunk:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.chunk_count }} chunk ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; ADD LR11 LR11 {{ cr.in_step }} ; INC LR12 1 ; BLT.S LR12 {{ cr.inner_count }} inner ;;
{% endif %}
    ADD LR8 LR8 {{ cr.outer_step }} ; INC LR9 1 ; BLT.S LR9 {{ cr.outer_count }} outer ;;
    HALT ;;
