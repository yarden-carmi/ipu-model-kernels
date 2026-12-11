    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    DEC LR2 1 ; INC LR1 {{ (s0_n + 127) // 128 }} ; INC LR6 127 ;;
    INC LR6 1 ;;
{% for i in range((s0_n + 126) // 127) %}
    INC LR8 {{ [127, s0_n - 127 * i] | min }} ;;
{% endfor %}
channel:
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 LR4 ;;
    SET LR12 {{ cr.rows }} ;;
group:
    SET LR13 CR0 ;;
    INC LR13 64 ;;
row:
    SET LR14 LR3 ; SET LR15 LR9 ;;
    LD.MULT R0 LR15 {{ cr.in0 }} ;;
{% for j in range((s0_k + 127) // 128) %}
    LD.MULT.CYCLIC LR14 {{ cr.w }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR10 {{ cr.full }}.L{% if not loop.last %} ; INC LR14 1 ; INC LR15 1 ; LD.MULT R0 LR15 {{ cr.in0 }}{% else %} ; LD.MULT R0 LR4 {{ cr.b }}{% endif %} ;;
{% endfor %}
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR10 {{ cr.one }}.L ; LD.MULT R0 LR11 {{ cr.in1 }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR10 {{ cr.one }}.L ; LD.MULT R0 LR11 {{ cr.c }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_c }}.L ; AGG.SUM LR10 {{ cr.one }}.L ; ADD LR9 LR9 {{ cr.chunks }} ; ADD LR11 LR11 LR1 ; DEC LR12 1 ;;
    DEC LR13 1 ; BEQ LR12 CR0 store ;;
    INC LR10 1 ; BNE LR13 CR0 row ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    BNE LR12 CR0 group ;;
    ADD LR3 LR3 {{ cr.chunks }} ; INC LR5 1 ; DEC LR8 1 ; BEQ LR8 CR1 end ;;
    BLT.S LR5 LR6 channel ;;
    SET LR5 CR0 ; INC LR4 1 ; B channel ;;
end:
    HALT ;;
