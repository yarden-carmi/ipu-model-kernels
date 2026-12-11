{# Keep the original tile-wise broadcast reduction. Gather one head of
   keys into feature rows so each broadcast produces up to 128 scores. #}
{% set aligned = 128 % k == 0 %}
{% set paired = in1_d2 == 64 %}
{% set packed_tail = in1_d2 % 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR5 {{ cr.b }} ; SET LR7 CR0 ;;
    DEC LR4 1 ;;
head:
    SET LR6 LR2 ; SET LR8 {{ cr.n }} ; SET LR12 CR0 ;;
key_tile:
    SET LR13 LR6 ; SET LR10 LR7 ; SET LR11 {{ cr.k }} ;;
key_feature:
    SET LR9 LR13 ; SET LR14 CR0 ; SET LR15 LR8 ;;
    DEC LR14 1 ; BLT.S {{ cr.brows }}.H LR8 key_full_count ;;
    B key_token ;;
key_full_count:
    SET LR15 CR0 ;;
    INC LR15 128 ;;
key_token:
{% if paired %}
    SET LR3 LR10 ;;
    INC LR3 64 ;;
key_pair:
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR14 {{ cr.arows }}.H ; INC LR14 1 ; DEC LR15 1 ; BEQ LR15 CR1 key_packed_done ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR14 {{ cr.arows }}.H ; INC LR14 1 ; INC LR9 1 ; DEC LR15 1 ; BNE LR15 CR1 key_pair ;;
key_packed_done:
{% elif packed_tail %}
    SET LR3 LR10 ;;
key_unaligned:
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR14 {{ cr.arows }}.H ; INC LR14 1 ; DEC LR15 1 ; BEQ LR15 CR1 key_unaligned_done ;;
    INC LR3 {{ packed_tail }} ; ADD LR9 LR9 {{ cr.brows }}.L ;;
    BLT.S LR3 {{ cr.brows }}.H key_unaligned ;;
    DEC LR3 128 ; INC LR9 1 ; B key_unaligned ;;
key_unaligned_done:
    {# Advance past the final token, as the aligned gather does. #}
    INC LR3 {{ packed_tail }} ; ADD LR9 LR9 {{ cr.brows }}.L ;;
    BLT.S LR3 {{ cr.brows }}.H key_unaligned_end ;;
    INC LR9 1 ;;
key_unaligned_end:
{% else %}
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR14 {{ cr.arows }}.H ; INC LR14 1 ; ADD LR9 LR9 {{ cr.brows }}.L ; DEC LR15 1 ; BNE LR15 CR1 key_token ;;
{% endif %}
    BLT.S LR8 {{ cr.brows }}.H key_tail ;;
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_in1 }}.L {{ cr.keys }} LR12 ; B key_advance ;;
key_tail:
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.H {{ cr.qf_in1 }}.L {{ cr.keys }} LR12 ;;
key_advance:
    INC LR12 1 ; DEC LR11 1 ; INC LR10 1 ; BEQ LR11 CR1 key_next_tile ;;
{% if not aligned %}
    BLT.S LR10 {{ cr.brows }}.H key_feature ;;
    SET LR10 CR0 ; INC LR13 1 ;;
{% endif %}
    B key_feature ;;
key_next_tile:
    DEC LR8 128 ; BLT.S {{ cr.brows }}.H LR8 next_key_tile ;;
    B queries ;;
next_key_tile:
    SUB LR9 LR9 LR13 ;;
    ADD LR6 LR6 LR9 ; B key_tile ;;

queries:
    SET LR6 LR1 ; SET LR3 {{ cr.m }} ; SET LR15 CR1 ;;
    INC LR15 1 ;;
row:
    SET LR12 CR0 ; SET LR8 {{ cr.n }} ;;
tile:
    SET LR9 LR6 ; SET LR13 LR7 ; SET LR11 {{ cr.k }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR12 {{ cr.keys }} LR0 ;;
{% macro mac(first) -%}
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}
{# Load one feature ahead. Peel the final MAC to avoid an out-of-bounds read. #}
{% if k == 1 %}
    {{ mac(true) }} ; INC LR12 1 ;;
{% else %}
    DEC LR13 1 ;;
    {{ mac(true) }} ; LD.MULT.CYCLIC LR12 {{ cr.keys }} LR0 ; INC LR12 1 ; INC LR13 1 ; DEC LR11 1 ;;
{% if not aligned %}
    B reduce_check ;;
reduce_next:
    {{ mac(false) }} ; LD.MULT.CYCLIC LR12 {{ cr.keys }} LR0 ; INC LR12 1 ; INC LR13 1 ; DEC LR11 1 ;;
reduce_check:
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.brows }}.H reduce_dispatch ;;
    SET LR13 CR0 ; INC LR9 1 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
reduce_dispatch:
    DEC LR13 1 ; BLT.S CR1 LR11 reduce_next ;;
{% elif k > 2 %}
reduce:
    {{ mac(false) }} ; LD.MULT.CYCLIC LR12 {{ cr.keys }} LR0 ; INC LR12 1 ; INC LR13 1 ; DEC LR11 1 ; BLT.S LR15 LR11 reduce ;;
{% endif %}
    {{ mac(false) }} ; INC LR13 1 ; INC LR12 1 ;;
{% endif %}
    DEC LR8 128 ; BLT.S {{ cr.brows }}.H LR8 full ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; ADD LR6 LR6 {{ cr.arows }}.L ; DEC LR3 1 ; BNE LR3 CR1 row ;;
    B row_done ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; B tile ;;
row_done:
    DEC LR5 1 ; BEQ LR5 CR1 done ;;
    ADD LR7 LR7 {{ cr.k }} ;;
next_head:
    BLT.S LR7 {{ cr.brows }}.H head ;;
    DEC LR7 128 ; INC LR1 1 ; INC LR2 1 ; B next_head ;;
done:
    HALT ;;
