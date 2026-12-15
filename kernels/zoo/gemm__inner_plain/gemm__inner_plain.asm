{# Direct dots reduce K lanes into the output position lane. #}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR4 CR0 ;;
    DEC LR7 1 ; DEC LR4 1 ; SET LR9 CR0 ;;
    DEC LR9 1 ; SET LR11 {{ cr.features }} ; SET LR13 {{ cr.group }} ;;
feature:
    SET LR3 CR0 ; SET LR2 CR0 ; SET LR5 CR0 ;;
    DEC LR3 1 ; INC LR5 {{ [128, out0_d1] | min - 1 }} ;;
position:
    SET LR6 LR4 ; SET LR8 {{ cr.chunks }} ;;
{% if (k + 127) // 128 <= 32 %}
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
{% for j in range((k + 127) // 128) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if j == 0 %}.FIRST{% endif %} LR2 {{ cr.full }}.L{% if not loop.last %} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1{% endif %} ;;
{% if not loop.last %}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
{% endif %}
{% endfor %}
    INC LR2 1 ; BLT.S LR2 LR5 position ;;
{% else %}
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.full }}.L ; DEC LR8 1 ; BEQ LR8 CR1 endchunk ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
chunk:
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; DEC LR8 1 ; BEQ LR8 CR1 endchunk ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
    B chunk ;;
endchunk:
    DEC LR3 1 ; INC LR2 1 ; BLT.S LR2 LR5 position ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR9 ; INC LR9 1 ;;
    ADD LR14 LR9 {{ cr.gap }} ;;
    ADD LR15 LR14 {{ cr.gap }} ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR14 ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR15 ;;
    ADD LR4 LR4 {{ cr.chunks }} ; DEC LR13 1 ; DEC LR11 1 ;;
    BEQ LR11 CR0 done ;;
    BNE LR13 CR0 feature ;;
    ADD LR9 LR9 {{ cr.gap }} ; SET LR13 {{ cr.group }} ;;
    ADD LR9 LR9 {{ cr.gap }} ; B feature ;;
done:
    HALT ;;
