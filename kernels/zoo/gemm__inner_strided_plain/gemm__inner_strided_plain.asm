{# Walk the transposed view in place.  Each weight row selects one batch
   lane in the packed output, so the accumulations never need a transpose. #}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 {{ cr.rows }} ; DEC LR7 1 ;;
row:
    ADD LR14 LR11 {{ cr.width }} ;;
    SET LR4 CR0 ; SET LR9 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR13 LR10 ; SET LR8 {{ cr.kcount }} ;;
tap:
{% if out0_d0 <= 32 %}
    SET LR2 LR13 ; LD.MULT R0 LR13 {{ cr.in0 }} ;;
{% for j in range(out0_d0) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 {{ 'LR11' if j % 2 == 0 else 'LR14' }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if not loop.last %} ; LD.MULT {{ 'R1' if j % 2 == 0 else 'R0' }} LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.batchstep }}{% else %} ; ADD LR13 LR13 {{ cr.kstep }} ; DEC LR8 1 ; BNE LR8 CR1 tap{% endif %} ;;
{% endfor %}
{% else %}
    SET LR2 LR13 ; SET LR3 {{ cr.batches }} ; LD.MULT R0 LR13 {{ cr.in0 }} ;;
    DEC LR3 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
batch:
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.batchstep }} ; DEC LR3 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BNE LR3 CR0 batch ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR13 LR13 {{ cr.kstep }} ; DEC LR8 1 ; BNE LR8 CR1 tap ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR9 1 ; BNE LR9 CR1 tile ;;
    INC LR11 1 ; DEC LR12 1 ; BEQ LR12 CR1 done ;;
    BLT.S LR11 {{ cr.width }} row ;;
    SET LR11 CR0 ; INC LR10 1 ; B row ;;
done:
    HALT ;;
