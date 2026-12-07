{# Exchange one feature bit with one token bit per stage. Each pair of
   source rows supplies both destination rows without reloading either. #}
{% macro exchange(parity, dest, advance) -%}
    MULT.VE LR0 CR1 0 LR0 {{ cr.width }}.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 {{ parity }} off LR0 ; {{ advance }} ;;
    MULT.VE LR1 CR1 0 LR0 {{ cr.width }}.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 {{ parity }} off LR2 ;
    ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ cr.qf_in1 }}.L {{ dest }} LR9 ;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR1 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR13 CR0 ;;
    SET LR15 {{ cr.b_batch }} ; INC LR1 128 ; INC LR2 1 ;;
transpose_tile:
{% for stage in range(7) %}
{% set span = 2**stage %}
{% set dest = cr.packed if stage == 6 else cr.blocks %}
    SET LR6 {{ 'LR4' if stage == 0 else 'CR0' }} ; SET LR8 {{ 'LR5' if stage == 6 else 'CR0' }} ; SET LR10 CR0 ;;
    SET LR14 CR0 ; SET LR3 CR0 ;;
{% if span > 1 %} INC LR14 {{ span-1 }} ;; {% endif %}
{% if stage < 6 %} INC LR3 {{ 64//span-1 }} ;; {% endif %}
{% if stage == 0 %}
    ADD LR7 LR6 {{ cr.steps }}.H ;;
{% else %}
    SET LR7 LR6 ;;
    INC LR7 {{ span + (128 if stage % 2 == 0 else 0) }} ;
{% if stage % 2 == 0 %} INC LR6 128 ; {% endif %}
{% if stage % 2 == 1 and stage != 6 %} INC LR8 128 ; {% endif %} ;;
{% endif %}
stage_{{ stage }}_group:
    SET LR11 CR0 ;;
stage_{{ stage }}_pair:
    LD.MULT R0 LR6 {{ cr.in1 if stage == 0 else cr.blocks }} ;;
    LD.MULT R1 LR7 {{ cr.in1 if stage == 0 else cr.blocks }} ;;
    {{ exchange('on', dest, 'SET LR9 LR8 ; ' ~ ('ADD LR6 LR7 ' ~ cr.steps ~ '.H' if stage == 0 else 'INC LR6 1 ; INC LR7 1')) }} INC LR8 1 ;;
    {{ exchange('on_inv', dest, 'INC LR9 ' ~ span) }} INC LR11 1 ;
{% if span > 1 %} BLT.S LR11 LR14 stage_{{ stage }}_pair ; {% endif %} ;;
{% if stage < 6 %}
    INC LR8 {{ span }} ;;
{% if stage > 0 %} INC LR6 {{ span }} ; INC LR7 {{ span }} ;; {% endif %}
{% if stage == 0 %} ADD LR7 LR6 {{ cr.steps }}.H ; {% endif %}
    INC LR10 1 ; BLT.S LR10 LR3 stage_{{ stage }}_group ;;
{% endif %}
{% endfor %}
    INC LR5 128 ; ADD LR4 LR4 LR12 ;;
    BLT.S LR4 LR15 transpose_tile ;;
    INC LR13 1 ; INC LR4 1 ;;
    BLT.S LR13 {{ cr.steps }}.H transpose_next_chunk ;;
    SUB LR4 LR4 {{ cr.steps }}.H ; SET LR13 CR0 ;;
    BEQ LR4 {{ cr.b_end }} compute_start ;;
    ADD LR15 LR4 {{ cr.b_batch }} ; B transpose_tile ;;
transpose_next_chunk:
    SUB LR4 LR4 {{ cr.b_batch }} ; INC LR15 1 ; B transpose_tile ;;

{% macro mac(slot, scalar, first=false) -%}
    MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
compute_start:
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    INC LR11 128 ;;
compute_head:
    SET LR6 LR4 ; SET LR14 CR0 ; SET LR15 {{ cr.k_heads }}.L ;;
    ADD LR15 LR15 LR2 ;;
    DEC LR15 1 ;;
    SET LR12 LR15 ;;
    DEC LR12 2 ;;
compute_tile:
    LD.MULT.CYCLIC LR6 {{ cr.packed }} LR11 ; SET LR7 LR1 ; SET LR8 {{ cr.sizes }}.L ; SET LR9 LR5 ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ; SUB LR9 LR9 {{ cr.sizes }}.H ;;
compute_row:
{% if k > 1 %}
    SET LR10 LR6 ; SET LR13 LR2 ;;
    {{ mac('LR11','LR2',true) }} LD.MULT.CYCLIC LR10 {{ cr.packed }} LR0 ; INC LR10 1 ;;
{% if k > 2 %}
compute_reduce:
    {{ mac('LR0','LR13') }} LD.MULT.CYCLIC LR10 {{ cr.packed }} LR0 ; INC LR10 1 ; INC LR13 1 ; BLT.S LR13 LR12 compute_reduce ;;
{% endif %}
{% endif %}
    {{ mac('LR11' if k == 1 else 'LR0','LR2' if k == 1 else 'LR15',k == 1) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;
    ADD LR9 LR9 {{ cr.sizes }}.H ; BEQ LR8 CR1 compute_tile_end ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ; ADD LR7 LR7 {{ cr.steps }}.L ; DEC LR8 1 ; B compute_row ;;
compute_tile_end:
    INC LR6 128 ; INC LR5 1 ; INC LR14 1 ;;
    BNE LR14 {{ cr.sizes }}.H compute_tile ;;
    SET LR5 LR9 ; ADD LR2 LR2 {{ cr.k_heads }}.L ; INC LR3 1 ;;
    INC LR5 1 ; BLT.S LR2 LR11 compute_same_chunk ;;
    SUB LR4 LR6 LR2 ; SET LR2 CR0 ; INC LR1 1 ;;
    ADD LR4 LR4 {{ cr.k_heads }}.L ; BNE LR3 {{ cr.k_heads }}.H compute_head ;;
    SET LR3 CR0 ; ADD LR1 LR7 CR1 ;
    BNE LR4 {{ cr.b_end }} compute_head ;;
    HALT ;;
compute_same_chunk:
    ADD LR4 LR4 {{ cr.k_heads }}.L ; B compute_head ;;
