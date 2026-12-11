{# Dot products use the incoming K-lane rows directly. #}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR15 CR0 ; DEC LR9 1 ;;
row:
    SET LR10 CR0 ; SET LR11 CR0 ;;
channel:
    SET LR12 CR0 ; SET LR13 CR0 ;;
batch_group:
    SET LR14 CR0 ;;
batch:
    ADD LR2 LR8 LR12 ; SET LR3 LR11 ;;
    LD.MULT R0 LR3 {{ cr.w }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR14 {{ cr.one }}.L ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    SET LR4 {{ cr.chunks }} ; LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ;;
{% if (k + 127) // 128 <= 32 %}
{% for j in range((k + 127) // 128) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR14 {{ cr.full }}.L{% if not loop.last %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1{% endif %} ;;
{% if not loop.last %}    LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ;;
{% endif %}{% endfor %}
{% else %}
chunk:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR14 {{ cr.full }}.L ; DEC LR4 1 ; BEQ LR4 CR1 chunk_end ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
    LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ; B chunk ;;
chunk_end:
{% endif %}
    ADD LR12 LR12 {{ cr.batch_step }} ; INC LR14 1 ; INC LR13 1 ;;
    BEQ LR13 {{ cr.batches }} store ;;
    BLT.S LR14 {{ cr.width }} batch ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ;;
    BLT.S LR13 {{ cr.batches }} batch_group ;;
    ADD LR11 LR11 {{ cr.weight_step }} ; INC LR10 1 ; BLT.S LR10 {{ cr.channels }} channel ;;
    ADD LR8 LR8 {{ cr.chunks }} ; INC LR15 1 ; BLT.S LR15 {{ cr.rows }} row ;;
    HALT ;;
