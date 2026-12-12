{% macro weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(src, first=false) %}MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
{% macro store(ds) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1{% endmacro %}
    SET LR1 CR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
    SET LR9 {{ cr.rows }} ; SET LR13 CR0 ; DEC LR1 1 ;;
    SET LR3 {{ cr.block }} ; SET LR15 CR0 ;; INC LR15 16 ;;
    SET LR14 CR0 ;; INC LR14 127 ;; INC LR14 1 ;;
    SET LR12 CR0 ;; INC LR12 125 ;;
row:
    SET LR4 CR0 ; SET LR7 {{ cr.tiles }} ;; DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR5 LR10 ; SET LR6 {{ cr.k }} ;;
    {{ weight() }} ;;
    {{ mac('CR1', true) }} ;;
{% if in0_d2 % 128 == 0 and k == in0_d2 %}
    SET LR6 {{ cr.chunks }} ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR5 CR0 ;;
    INC LR2 1 ;;
    DEC LR5 1 ;;
    {{ weight() }} ;;
fast_feature:
    {{ mac('LR5') }} ; {{ weight() }} ; INC LR5 1 ; BLT.S LR5 LR12 fast_feature ;;
    {{ mac('LR5') }} ; INC LR5 1 ; DEC LR6 1 ; BNE LR6 CR1 chunk ;;
{% else %}
feature:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR11 LR5 ;;
    {{ weight() }} ;;
    {{ mac('LR11') }} ; INC LR5 1 ; DEC LR6 1 ; BEQ LR6 CR1 tile_done ;;
    BLT.S LR5 LR14 feature ;;
    SET LR5 CR0 ; INC LR2 1 ; B feature ;;
{% endif %}
tile_done:
    DEC LR7 1 ; BEQ LR7 CR1 last_tile ;;
    {{ store(cr.full) }} ; B tile ;;
last_tile:
    {{ store(cr.tail) }} ;;
{% if out0_d2 % 128 == 0 and out0_d1 % 16 != 0 %}
    BNE LR3 CR1 no_output_pad ;;
    SET LR11 {{ cr.pad_rows }} ;;
output_pad:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; DEC LR11 1 ; BNE LR11 CR1 output_pad ;;
no_output_pad:
{% endif %}
    DEC LR9 1 ; BEQ LR9 CR1 done ;;
    ADD LR8 LR8 {{ cr.step_rows }} ; INC LR13 1 ;;
    BLT.S LR10 LR14 no_carry ;;
    SUB LR10 LR10 LR14 ; INC LR8 1 ;;
no_carry:
    DEC LR3 1 ; BEQ LR3 CR1 batch_end ;;
    B row ;;
align_group:
    BEQ LR10 CR0 aligned ;;
    INC LR8 1 ;;
aligned:
    SET LR13 CR0 ; SET LR10 CR0 ; B row ;;
batch_end:
    SET LR3 {{ cr.block }} ; B align_group ;;
done:
    HALT ;;
