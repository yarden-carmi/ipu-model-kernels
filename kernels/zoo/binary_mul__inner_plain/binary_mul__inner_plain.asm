# out[r*P + p, :] = in0[p*R + r, :] * in1[r, :]   (in0 [1,P,R,128], in1 [1,1,R,128], out [1,P,R,128] stored rows [0,2,1])
# P = in0_d1 planes, R = in0_d2 rows per plane. Per group r: one word loads in1 row r into R0, then P plane words.
# One R_CYCLIC slot (LR0 = 0): each word multiplies the row loaded by the word before and loads the next in0 row.
# LR0 = 0 slot, LR1 = in0 row pointer, LR2 = out row, LR3 = group r, LR4 = inner counter, LR15 = 0.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR15 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; DEC LR2 1 ;;
grp:
    LD.MULT R0 LR3 {{ cr.in1 }} ; SET LR4 {{ cr.pm2 }} ;;
{% if in0_d1 == 1 %}
    MULT.RC.VV LR0 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR1 LR1 {{ cr.one }} ; INC LR2 1 ; INC LR3 1 ; BNE LR3 {{ cr.lastg }} grp ;;
{% else %}
inner:
    MULT.RC.VV LR0 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR1 LR1 {{ cr.groups }} ; INC LR2 1 ; DEC LR4 1 ; BNE LR4 CR0 inner ;;
    MULT.RC.VV LR0 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SUB LR1 LR1 {{ cr.wrap }} ; INC LR2 1 ; INC LR3 1 ; BNE LR3 {{ cr.lastg }} grp ;;
{% endif %}
    HALT ;;
