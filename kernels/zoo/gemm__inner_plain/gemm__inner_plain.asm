{% set f = cr.full ~ '.L' %}
 SET LR0 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
 SET LR12 CR0 ; DEC LR7 1 ;;
row:
 SET LR9 {{ cr.blocks }} ; SET LR10 CR0 ; SET LR11 CR0 ;;
block:
 LD.MULT R0 LR10 {{ cr.b }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 LR6 ; SET LR5 CR0 ;;
{% if k % 128 == 0 %}
 SET LR3 {{ cr.width }} ;;
segment:
 LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR5 CR0 ;;
 DEC LR5 1 ;;
 LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ;;
{% for group in range(4) %}
{% for i in range(32) %}
 MULT.RC.VE LR0 LR5 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; INC LR11 1{% if group != 3 or i != 31 %} ; LD.MULT.CYCLIC LR11 {{ cr.w }} LR0{% else %} ; INC LR2 1 ; B segment_end{% endif %} ;;
{% endfor %}
{% endfor %}
segment_end:
 DEC LR3 1 ; BNE LR3 CR1 segment ;;
{% else %}
 SET LR3 {{ cr.k }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
k_loop:
 LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ;;
 MULT.RC.VE LR0 LR5 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; DEC LR3 1 ;;
 INC LR5 1 ;;
 BLT.S LR5 {{ cr.lanes }} no_wrap ;;
 BEQ LR3 CR0 no_wrap ;;
 SET LR5 CR0 ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
no_wrap:
 BNE LR3 CR0 k_loop ;;
{% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR10 1 ; DEC LR9 1 ; BNE LR9 CR1 block ;;
 B next_row ;;
next_row:
 ADD LR6 LR6 {{ cr.width }} ; INC LR12 1 ;;
 BLT.S LR12 {{ cr.rows }} row ;;
 HALT ;;
