{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
 MULT.VE LR0 {{ coefficient }} 0 LR0 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR4 CR0 ; SET LR15 CR0 ;;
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
 SET LR14 CR0 ;;
 INC.MODP2 LR14 {{ cr.width }} 7 ;;
 BNE LR14 CR0 plane ;;
 SET LR14 CR0 ;;
 INC LR14 127 ;;
 BNE LR14 {{ cr.tail_limit }}.L plane ;;
fast_plane:
 SET LR2 LR4 ; SET LR3 LR15 ; SET LR1 CR0 ;;
fast_chunk:
 SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
fast_column:
 SET LR5 LR2 ; SET LR6 CR0 ;;
fast_block:
 SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
 SET LR13 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
fast_row:
 MULT.RC.VV LR12 R0 0 LR12 {{ full }} {{ qi }} ; ACC.RESHAPE LRD8 LRD10 7 ; ADD LR5 LR5 {{ cr.ic }}.L ; INC LR13 1 ; BEQ LR13 {{ cr.tail_limit }}.L fast_store ;;
 ADDBI LRD10 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; B fast_row ;;
fast_store:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
 INC LR3 1 ; INC LR6 1 ;;
 BLT.S LR6 {{ cr.blocks }} fast_block ;;
 ADD LR3 LR3 {{ cr.column_skip }} ; ADDBI LRD8 1 ; INC LR7 1 ;;
 INC LR1 1 ;;
 BLT.S LR7 {{ cr.tail_limit }}.H fast_column ;;
 INC LR2 1 ;;
 BLT.S LR1 {{ cr.width }} fast_chunk ;;
 ADD LR4 LR4 {{ cr.plane_rows }} ; INC LR0 1 ; ADD LR15 LR15 {{ cr.blocks }} ;;
 BNE LR0 {{ cr.ic }}.H fast_next_plane ;;
 SET LR0 CR0 ; SUB LR15 LR3 {{ cr.column_skip }} ;;
fast_next_plane:
 BLT.S LR4 {{ cr.total_rows }} fast_plane ;;
 HALT ;;
plane:
 SET LR1 CR0 ; SET LR7 CR0 ; SET LR2 LR4 ;;
 SET LR8 CR0 ; SET LR9 CR0 ; SET LR3 LR15 ;;
column:
 SET LR5 LR2 ; SET LR6 CR0 ;;
block:
 SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
 SET LR13 CR0 ;;
 SET LR14 CR0 ; INC LR14 128 ; INC LR6 1 ; BNE LR6 {{ cr.blocks }} rows ;;
 SET LR14 {{ cr.tail_limit }}.L ; INC LR14 1 ;;
rows:
 LD.MULT R0 LR5 {{ cr.in0 }} ;;
 BEQ LR14 CR1 row_single ;;
 MULT.RC.VV LR12 R0 0 LR12 {{ full }} {{ qi }} ; ACC.RESHAPE LRD8 LRD10 7 ; ADD LR5 LR5 {{ cr.ic }}.L ; INC LR13 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
 DEC LR14 1 ;;
row_loop:
 MULT.RC.VV LR12 R0 0 LR12 {{ full }} {{ qi }} ; ACC.RESHAPE LRD8 LRD10 7 ; ADD LR5 LR5 {{ cr.ic }}.L ; ADDBI LRD10 1 ; INC LR13 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR13 LR14 row_loop ;;
 ADDBI LRD10 1 ;;
row_single:
 MULT.RC.VV LR12 R0 0 LR12 {{ full }} {{ qi }} ; ACC.RESHAPE LRD8 LRD10 7 ;;
 BEQ LR6 {{ cr.blocks }} store_tail ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; B stored ;;
store_tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
stored:
 INC LR3 1 ; BLT.S LR6 {{ cr.blocks }} block ;;
 ADD LR3 LR3 {{ cr.column_skip }} ; INC LR1 1 ; INC.MODP2 LR7 CR1 7 ;;
 ADDBI LRD8 1 ;;
 BNE LR7 CR0 same_chunk ;;
 INC LR2 1 ; SET LR8 CR0 ; SET LR9 CR0 ;;
same_chunk:
 BLT.S LR1 {{ cr.width }} column ;;
 ADD LR4 LR4 {{ cr.plane_rows }} ; INC LR0 1 ; ADD LR15 LR15 {{ cr.blocks }} ;;
 BNE LR0 {{ cr.ic }}.H next_plane ;;
 SET LR0 CR0 ; SUB LR15 LR3 {{ cr.column_skip }} ;;
next_plane:
 BLT.S LR4 {{ cr.total_rows }} plane ;;
 HALT ;;
