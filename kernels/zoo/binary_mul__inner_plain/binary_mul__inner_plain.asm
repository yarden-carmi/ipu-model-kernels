{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
 MULT.VE LR0 {{ coefficient }} 0 LR0 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 {{ product('CR0', 'ADD.FIRST') }}
 {% for i in range(5) %}
 LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
 INC LR0 1 ;;
 {% endfor %}
 SET LR0 CR0 ;;
 ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.scalar }} ;;
 {{ product('CR0', 'ADD.FIRST') }}
 {% for i in range(3) %}
 {{ product('CR1', 'SUB') }}
 {% endfor %}
 ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
 LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
 SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 SET LR14 CR0 ;;
 SET LR13 CR0 ;;
 INC LR13 128 ;;
plane:
 SET LR4 CR0 ; SET LR5 LR1 ;;
height:
 SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 LR5 ;;
 ADD LR2 LR14 LR4 ;;
column:
 SET LR9 LR8 ; SET LR10 CR0 ;;
 BEQ LR4 {{ cr.out_blocks }} done ;;
 ADD LR11 LR4 CR1 ; BEQ LR11 {{ cr.out_blocks }} tail_rows ;;
 SET LR12 LR13 ; B row_setup ;;
tail_rows:
 SET LR12 {{ cr.height_tail }} ;;
row_setup:
 SET LR15 LR12 ; DEC LR10 1 ;;
 DEC LR15 2 ;;
row:
 LD.MULT R0 LR9 {{ cr.in0 }} ;;
 MULT.RC.VE LR0 LR7 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR10 {{ cr.one_ds }}.L ; ADD LR9 LR9 {{ cr.blocks }} ; INC LR10 1 ; BLT.S LR10 LR15 row ;;
 ADD LR11 LR4 CR1 ; BEQ LR11 {{ cr.out_blocks }} store_tail ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B stored ;;
store_tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
stored:
 ADD LR2 LR2 {{ cr.out_blocks }} ; INC LR6 1 ; INC LR7 1 ;;
 BNE LR7 LR13 next_column ;;
 SET LR7 CR0 ; BLT.S LR6 {{ cr.width }} advance_block ;;
 B next_column ;;
advance_block:
 INC LR8 1 ;;
next_column:
 BLT.S LR6 {{ cr.width }} column ;;
 SUB LR9 LR9 LR8 ; INC LR4 1 ;;
 ADD LR5 LR5 LR9 ; BLT.S LR4 {{ cr.out_blocks }} height ;;
 SUB LR14 LR2 LR4 ; INC LR3 1 ;;
 INC LR14 1 ; ADD LR1 LR1 {{ cr.plane_rows }} ;;
 BLT.S LR3 {{ cr.planes }} plane ;;
done:
 HALT ;;
