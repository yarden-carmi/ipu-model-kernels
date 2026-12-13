{% if broadcast == 'none' %}
    # Each output row consumes two distinct input rows. Both loads use the
    # load slot, so the two-word loop is load-bandwidth limited.
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    DEC LR2 1 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
loop_none:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ;;
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR0 1 ; INC LR2 1 ; LD.MULT R0 LR0 {{ cr.in1 }} ; BLT.S LR2 {{ cr.last_row }} loop_none ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; DEC LR2 1 ;;
pixel:
    SET LR6 CR0 ;;
block:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
{% if broadcast == 'row' or broadcast == 'scalar' %}
    MULT.RC.VE LR4 LR4 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR0 1 ; INC LR2 1 ; INC LR6 1 ;;
{% else %}
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR0 1 ; INC LR2 1 ; INC LR6 1 ;;
{% endif %}
    {% if broadcast == 'col' %}INC LR1 1 ; {% endif %}BLT.S LR6 {{ cr.blocks }} block ;;
{% if broadcast == 'row' %}
    INC LR1 1 ;;
{% elif broadcast == 'col' %}
    SET LR1 CR0 ;;
{% endif %}
    INC LR5 1 ; BLT.S LR5 {{ cr.pixels }} pixel ;;
    HALT ;;
{% endif %}
