{% macro step(first, last) %}
    MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR2 {{ cr.active }}.L {% if not last %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 {% endif %}; INC LR1 1 {% if last %}; INC LR6 1 ; BEQ LR6 {{ cr.rowsm1 }} last {% endif %};;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR4 CR0 ; SET LR7 CR0 ;;
    INC LR7 127 ;;
    INC LR7 1 ; SET LR5 CR1 ;;
    INC LR5 1 ; BEQ {{ cr.spatial }} {{ cr.special }} fast_channel ;;
channel:
    SET LR3 {{ cr.spatial }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    BEQ LR3 CR1 single ;;
    MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.active }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; DEC LR3 1 ;;
    BEQ LR3 CR1 final_row ;;
remaining:
    MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.active }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; DEC LR3 1 ; BNE LR3 LR5 remaining ;;
final_row:
    MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.active }}.L ; INC LR1 1 ; BEQ CR0 CR0 channel_done ;;
single:
    MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.active }}.L ; INC LR1 1 ;;
channel_done:
    INC LR2 1 ; INC LR6 1 ;;
    BEQ LR6 {{ cr.rows }} last ;;
    BLT.S LR2 LR7 channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR2 CR0 ;;
    INC LR4 1 ; BEQ CR0 CR0 channel ;;
fast_channel:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {% for i in range(28) %}{{ step(i == 0, i == 27) }}{% endfor %}
    INC LR2 1 ; BLT.S LR2 {{ cr.laneend }} fast_channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR2 CR0 ;;
    INC LR4 1 ; BEQ CR0 CR0 fast_channel ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastv }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    HALT ;;
