{# Direct dot products: reduce channel lanes into spatial output lanes. #}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
    SET LR14 CR0 ; SET LR12 {{ cr.batches }} ; DEC LR5 1 ;;
batch:
    SET LR13 {{ cr.channels }} ; SET LR14 CR0 ;;
channel:
    SET LR1 LR7 ; SET LR8 CR0 ; SET LR4 CR0 ;;
    DEC LR1 1 ;;
pixel:
    SET LR2 LR14 ;;
    DEC LR2 1 ;;
    LD.MULT R0 LR2 {{ cr.w }} ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.full }}.L ; LD.MULT R0 LR2 {{ cr.w }} ; INC LR2 1 ;;
{% for chunk in range((k + 127) // 128) %}
{% for digit in range(3) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L{% if digit < 2 %} ; LD.MULT R0 LR2 {{ cr.w }} ; INC LR2 1{% elif not loop.last or chunk + 1 < (k + 127) // 128 %} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1{% endif %} ;;
{% if digit == 2 and chunk + 1 < (k + 127) // 128 %}
    LD.MULT R0 LR2 {{ cr.w }} ; INC LR2 1 ;;
{% endif %}
{% endfor %}
{% endfor %}
    INC LR4 1 ; INC LR8 1 ;;
    BEQ LR8 {{ cr.spatial }} last ;;
    BLT.S LR4 {{ cr.full_count }} pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR4 CR0 ; B pixel ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ADD LR14 LR14 {{ cr.coeff_stride }} ; DEC LR13 1 ; BNE LR13 CR1 channel ;;
    ADD LR7 LR7 {{ cr.batch_stride }} ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
    HALT ;;
