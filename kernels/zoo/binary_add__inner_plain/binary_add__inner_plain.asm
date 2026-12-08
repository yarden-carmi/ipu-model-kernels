{% macro gather(next_load, updates) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; {{ next_load }} ; {{ updates }} ;;
{% endmacro %}

{% macro add_store(next_load, branch) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR9 {{ cr.gather_start }} ; SET LR4 CR0 ; {{ next_load }} ; {{ branch }} ;;
{% endmacro %}

# Byte 7 of LRD6 selects the channel in each in1 row. Byte 7 of
# LRD8 walks the destination lanes backwards, from 127 to 0.
    SET LR5 {{ cr.minus_one }} ; SET LR9 {{ cr.gather_start }} ; INC LR13 127 ;;
batch:
    SET LR11 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
channel:
    SET LR10 CR0 ; SET LR3 LR13 ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
gather_lane:
    {{ gather('LD.MULT R0 LR3 ' ~ cr.in1, 'DEC LR3 1 ; INC LR4 1 ; ADDBI LRD8 -1 ; BLT.S LR4 ' ~ cr.count ~ ' gather_lane') }}
    # Prefetch in0 for the add, which in turn prefetches the next chunk.
    {{ gather('LD.MULT R0 LR5 ' ~ cr.in0, 'ADDBI LRD8 -1 ; INC LR10 1 ; INC LR5 1 ; BGE.S LR10 ' ~ cr.chunks ~ ' last_chunk') }}
    {{ add_store('INC LR3 255 ; LD.MULT R0 LR3 ' ~ cr.in1, 'BEQ LR0 CR0 gather_lane') }}
last_chunk:
    {{ add_store('NOP', 'NOP') }}
    ADDBI LRD6 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.channels }} channel ;;
    ADD LR13 LR13 {{ cr.width }} ; INC LR12 1 ; BLT.S LR12 {{ cr.batches }} batch ;;
    HALT ;;
