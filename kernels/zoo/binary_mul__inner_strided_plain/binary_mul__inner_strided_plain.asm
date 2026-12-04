{#- binary_mul_scalar on a heads view: out0[b,h,s,:] = in0[b,s,h*D:(h+1)*D] * scalar.
    in0 is [B, S, L] with L along lanes (ic chunks of 128 per row); out0 rows (b,h,s) of D lanes, pad 0.
    The scalar is broadcast from R0.
    Crossing windows ping-pong between cyclic slot pairs. Single-chunk windows
    prefetch the next row in the multiply/store word. -#}
{% macro product(window, dst='LR1') %}
    MULT.RC.VE {{ window }} LR0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;
    INC {{ dst }} 1 ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} {{ dst }} ;
{% endmacro %}
{% macro crossing(window, next_first, next_second, loop, drain) %}
    ADD LR7 LR7 LR15 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} {{ next_first }} ;;
    {{ product(window) }} ADD LR14 LR14 LR15 ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} {{ next_second }} ;
    DEC LR6 1 ; BLT.S CR1 LR6 {{ loop }} ;;
    B {{ drain }} ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR0 CR0 ; SET LR2 CR0 ;;
    # Form a row of ones, then generate rsqrt(head width) in the active format.
    MULT.VE LR0 CR0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ; DEC LR1 1 ; SET LR10 CR0 ; SET LR8 CR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ; INC LR8 128 ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.head_width }} 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ; SET LR7 {{ cr.out0_d2 }} ; BEQ LR9 CR0 tiled ;;
    ADD LR9 LR8 LR8 ;;
    ADD LR11 LR9 LR8 ;;
batch:
    SET LR5 CR0 ; SET LR4 CR0 ; SET LR3 CR0 ;;
head:
    ADD LR7 LR10 LR3 ; SET LR6 {{ cr.out0_d2 }} ;;
    DEC LR6 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; BGE.S {{ cr.wrap_limit }} LR4 single_head ;;
    ADD LR14 LR7 CR1 ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR8 ;;
    ADD LR12 LR4 LR9 ; BEQ LR6 CR0 drain_a ;;
cross_a:
    {{ crossing('LR4', 'LR9', 'LR11', 'cross_b', 'drain_b') }}
cross_b:
    {{ crossing('LR12', 'LR0', 'LR8', 'cross_a', 'drain_a') }}
drain_b:
    {{ product('LR12') }} B head_done ;;
single_head:
    BEQ LR6 CR0 drain_a ;;
single_row:
    {{ product('LR4') }} ADD LR7 LR7 LR15 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; DEC LR6 1 ; BLT.S CR1 LR6 single_row ;;
drain_a:
    {{ product('LR4') }} ;;
head_done:
    # The branch sees the old lane offset, before the modular increment.
    INC LR5 1 ; INC.MODP2 LR4 LR13 7 ; BGE.S LR4 {{ cr.wrap_limit }} wrapped ;;
    BLT.S LR5 {{ cr.out0_d1 }} head ;;
batch_done:
    ADD LR10 LR10 {{ cr.brows }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.out0_d0 }} batch ;;
    HALT ;;
wrapped:
    INC LR3 1 ; BLT.S LR5 {{ cr.out0_d1 }} head ;;
    B batch_done ;;

{# Process the four heads of a sequence position together. Head 0 only
   uses slot 0, so its word can load slot 1 for the later heads. Head 3
   uses the old contents of both slots while prefetching the next slot 0. #}
{% macro tile_last(advance) %}
    {{ product('LR12', 'LR4') }} ADD LR5 LR5 LR15 ; {{ advance }} ;
{% endmacro %}
{% macro tile_step() %}
    {{ tile_last('ADD LR6 LR6 LR15') }} LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; B tile_row ;;
{% endmacro %}
tiled:
    ADD LR11 LR13 LR13 ; SET LR5 CR0 ;;
    ADD LR12 LR11 LR13 ; SET LR4 LR1 ; SET LR10 CR1 ;;
tile_batch:
    # LR4 holds the last output offset of the previous batch (-1 at entry).
    SET LR1 LR4 ; ADD LR6 LR5 CR1 ; SET LR7 {{ cr.out0_d2 }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    # Seed each subsequent head's output pointer in the preceding head's store word.
    {{ product('LR0') }} ADD LR2 LR1 {{ cr.out0_d2 }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR8 ;;
    {{ product('LR13', 'LR2') }} ADD LR3 LR2 {{ cr.out0_d2 }} ;;
    {{ product('LR11', 'LR3') }} ADD LR4 LR3 {{ cr.out0_d2 }} ; DEC LR7 1 ; BEQ LR7 CR1 tile_drain ;;
    {{ tile_step() }}
tile_row:
    {{ product('LR0') }} LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR8 ;;
    {{ product('LR13', 'LR2') }} ;;
    {{ product('LR11', 'LR3') }} DEC LR7 1 ; BEQ LR7 CR1 tile_drain ;;
    {{ tile_step() }}
tile_drain:
    # LR6 is reseeded at the next batch, freeing a slot for the batch count.
    {{ tile_last('INC LR10 1') }} BLT.S LR10 {{ cr.out0_d0 }} tile_batch ;;
    HALT ;;
