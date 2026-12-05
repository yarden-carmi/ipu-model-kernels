    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    SET LR9 CR0 ;;
    INC LR9 128 ;;
transpose_feature:
    SET LR5 LR2 ; SET LR6 CR0 ; SET LR4 CR0 ;;
transpose_tile:
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR7 CR0 ;;
    ADD LR8 LR4 LR9 ;;
    BGT.S LR8 {{ cr.m }} transpose_lane ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    SET LR8 CR0 ;;
    INC LR8 125 ;;
    MULT.EE LR1 CR1 0 LR14 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD14 LRD12 0 ; LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 LR10 ;;
transpose_fast:
    MULT.EE LR1 CR1 0 LR14 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD14 LRD12 0 ; LD.MULT R0 LR5 {{ cr.in0 }} ; ADDBI LRD12 1 ; ADD LR5 LR5 LR10 ; INC LR7 1 ; BLT.S LR7 LR8 transpose_fast ;;
    MULT.EE LR1 CR1 0 LR14 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD14 LRD12 0 ; ADDBI LRD12 1 ; ADD LR4 LR4 LR9 ; ADD LR5 LR5 LR10 ;;
    B transpose_store ;;
transpose_lane:
    BGE.S LR4 {{ cr.m }} zero_lane ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.EE LR1 CR1 0 LR14 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD14 LRD12 0 ;;
    B lane_done ;;
zero_lane:
    MULT.EE LR1 CR0 0 LR14 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD14 LRD12 0 ;;
lane_done:
    ADDBI LRD12 1 ; ADD LR5 LR5 LR10 ; INC LR7 1 ;;
    INC LR4 1 ;;
    BLT.S LR7 LR9 transpose_lane ;;
transpose_store:
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L {{ cr.trans }} LR3 ;;
    INC LR3 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.mc }} transpose_tile ;;
    INC LR0 1 ; INC.MODP2 LR1 CR1 7 ;;
    BNE LR1 CR0 transpose_same ;;
    INC LR2 1 ;;
transpose_same:
    BLT.S LR0 LR11 transpose_feature ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 32 ;;
    BEQ LR15 {{ cr.k }} aligned_start ;;
generic_start:
    SET LR15 CR0 ;;
    INC LR15 127 ;;
head:
    SET LR4 CR0 ; SET LR5 LR1 ;;
column:
    SET LR6 CR0 ; SET LR14 LR2 ;;
tile:
    SET LR7 LR14 ; SET LR8 LR3 ; SET LR9 {{ cr.k }} ;;
    SET LR12 LR5 ;;
{% macro mac(first, branch='') %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in1 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; ADD LR7 LR7 {{ cr.mc }} ; DEC LR9 1 {{ branch }} ;;
{% endmacro %}
    {# Seed the accumulator with the first product, including for k=1. #}
    LD.MULT R0 LR12 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.trans }} LR0 ;;
    {{ mac(true) }}
    BZ LR9 reduced ;;
    BLT.S LR8 LR15 segment_bound ;;
next_chunk:
    SUB LR8 LR0 CR1 ; INC LR12 1 ; LD.MULT R0 LR12 {{ cr.in1 }} ;;
segment_bound:
    {# Reuse R0 up to the end of its row or the end of the head. #}
    ADD LR13 LR8 LR9 ;;
    BLT.S LR13 LR15 segment ;;
    SET LR13 LR15 ;;
segment:
    LD.MULT.CYCLIC LR7 {{ cr.trans }} LR0 ; INC LR8 1 ;;
    BGE.S LR8 LR13 segment_last ;;
    DEC LR13 2 ; DEC LR8 1 ;;
segment_loop:
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{ cr.trans }} LR0 ; ADD LR7 LR7 {{ cr.mc }} ; DEC LR9 1 ; INC LR8 1 ; BLT.S LR8 LR13 segment_loop ;;
    INC LR8 1 ;;
segment_last:
    {{ mac(false) }}
    BNZ LR9 next_chunk ;;
reduced:
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.mc }} store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    B stored ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
stored:
    INC LR10 1 ; INC LR14 1 ;;
    BLT.S LR6 {{ cr.mc }} tile ;;
    ADD LR5 LR5 {{ cr.brows }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.n }} column ;;
    SET LR12 CR0 ;;
head_offset:
    ADD LR2 LR2 {{ cr.mc }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.k }} head_offset ;;
    INC LR11 1 ; ADD LR3 LR3 {{ cr.k }} ; SET LR12 CR0 ;;
    INC LR12 128 ;;
head_normalize:
    BLT.S LR3 LR12 head_ready ;;
    SUB LR3 LR3 LR12 ; INC LR1 1 ;;
    B head_normalize ;;
head_ready:
    BLT.S LR11 {{ cr.b }} head ;;
    HALT ;;

{# 32-feature heads never straddle a packed input row. Keep a full
   128-token vector on the lanes, and pin its first feature across columns.
   The spare load slot on the last product prefetches the next column. #}
{% macro aligned_mac(slot, first=false) -%}
    MULT.RC.VE {{ slot }} LR8 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in1 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro aligned_tile(name, ds) %}
    SET LR12 LR1 ; SET LR6 {{ cr.n }} ; ADD LR10 LR4 LR5 ;;
    ADD LR14 LR2 LR5 ; SUB LR10 LR10 {{ cr.mc }} ;;
    LD.MULT.CYCLIC LR14 {{ cr.trans }} LR15 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
aligned_column_{{ name }}:
    {{ aligned_mac('LR15', true) }} SET LR8 LR3 ; ADD LR7 LR14 {{ cr.mc }} ; ADD LR10 LR10 {{ cr.mc }} ; LD.MULT.CYCLIC LR7 {{ cr.trans }} LR0 ;;
{% for i in range(1, 31) %}
    {{ aligned_mac('LR0') }} INC LR8 1 ; ADD LR7 LR7 {{ cr.mc }} ; LD.MULT.CYCLIC LR7 {{ cr.trans }} LR0 ; {% if i == 30 %}DEC LR6 1 ; BEQ LR6 CR1 aligned_last_{{ name }} ;{% endif %} ;;
{% endfor %}
    {{ aligned_store(ds) }} LD.MULT R0 LR12 {{ cr.in1 }} ; ADD LR12 LR12 {{ cr.brows }} ; B aligned_column_{{ name }} ;;
aligned_last_{{ name }}:
    {{ aligned_store(ds) }} ;;
{% endmacro %}
{% macro aligned_store(ds) -%}
    {{ aligned_mac('LR0') }} INC LR8 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.{{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;
{%- endmacro %}
aligned_start:
    INC LR15 96 ; SET LR4 CR0 ;;
aligned_head:
    SET LR5 CR0 ; SET LR13 {{ cr.mc }} ;;
    DEC LR13 1 ;;
aligned_tile_full:
    BEQ LR5 LR13 aligned_tile_tail ;;
    {{ aligned_tile('full', 'L') }}
    INC LR5 1 ; B aligned_tile_full ;;
aligned_tile_tail:
    {{ aligned_tile('tail', 'H') }}
    INC LR11 1 ; ADD LR4 LR10 CR1 ;;
    BEQ LR11 {{ cr.b }} aligned_done ;;
    ADD LR3 LR3 {{ cr.k }} ;;
    BLT.S LR3 LR15 aligned_next_head ;;
    DEC LR3 128 ; INC LR1 1 ;;
aligned_next_head:
    SET LR7 CR1 ;;
aligned_head_advance:
    ADD LR2 LR2 {{ cr.mc }} ; INC LR7 1 ; BLT.S LR7 {{ cr.k }} aligned_head_advance ;;
    B aligned_head ;;
aligned_done:
    HALT ;;
