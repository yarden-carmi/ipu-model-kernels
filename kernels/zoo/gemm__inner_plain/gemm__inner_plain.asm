 SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
 DEC LR7 1 ; SET LR8 {{ cr.batch_count }} ; SET LR10 CR0 ;;
 SET LR15 CR0 ;;
 INC LR15 128 ;;
batch:
 SET LR9 {{ cr.pairs }} ; SET LR11 CR0 ;;
pair:
 SET LR13 LR1 ; SET LR12 {{ cr.msize }} ; SET LR14 {{ cr.pair_size }} ;;
row:
 LD.MULT R0 LR10 {{ cr.b }} ; SET LR4 CR0 ;;
 MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ;;
lane:
 SET LR2 LR13 ; SET LR3 LR11 ; SET LR6 {{ cr.width }} ;;
{% if (k + 127) // 128 <= 32 %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% for chunk_id in range((k + 127) // 128) %}
 LD.MULT R0 LR3 {{ cr.w }} ; INC LR2 1 ;;
 MULT.RC.VV {{ 'LR0' if chunk_id % 2 == 0 else 'LR15' }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L ; INC LR3 1{% if not loop.last %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} {{ 'LR15' if chunk_id % 2 == 0 else 'LR0' }}{% endif %} ;;
{% endfor %}
{% else %}
chunk:
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 LD.MULT R0 LR3 {{ cr.w }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L ; INC LR2 1 ; INC LR3 1 ; DEC LR6 1 ; BNE LR6 CR1 chunk ;;
{% endif %}
 ADD LR13 LR13 {{ cr.width }} ; DEC LR12 1 ; DEC LR14 1 ;;
 BNE LR12 CR0 no_wrap ;;
 SET LR13 LR1 ; SET LR12 {{ cr.msize }} ; ADD LR11 LR11 {{ cr.width }} ;;
no_wrap:
 INC LR4 1 ; BEQ LR14 CR0 store_last ;;
 BLT.S LR4 {{ cr.lanes }} lane ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; B row ;;
store_last:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR9 1 ; BNE LR9 CR1 pair ;;
 ADD LR1 LR1 {{ cr.batch_stride }} ; DEC LR8 1 ; BNE LR8 CR1 batch ;;
 HALT ;;
