{# Pack eight query positions by sixteen K channels in each scratch row.
   Keep K order intact in the dot product. LR10 is the zero cyclic slot. #}
    SET LR10 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    DEC LR15 1 ;;
batch:
    SET LR0 {{ cr.lanes_lo }} ; SET LR1 {{ cr.lanes_hi }} ; SET LR7 LR13 ;;
    SET LR6 {{ cr.query }}.L ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
pack_block:
    SET LR4 LR7 ; SET LR5 {{ cr.packed }}.L ;;
    SUB LR4 LR4 {{ cr.query }}.H ;;
pack_chunk:
    SET LR2 {{ cr.lanes_lo }} ; SET LR3 {{ cr.lanes_hi }} ; ADD LR4 LR4 {{ cr.query }}.H ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR10 ;;
    {% for j in range(16) %}
    MULT.RC.VE LR10 CR1 0 LR10 {{ cr.packed }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0
    {%- if j %} ; ADDBI LRD2 8 {% endif %}
    {%- if j < 15 %} ; ADD LR4 LR4 {{ cr.query }}.H ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR10
    {%- else %} ; INC LR8 1 ; DEC LR5 1 ; ACTIVATE.QUANTIZE identity {{ cr.packed }}.H {{ cr.qf_in0 }}.L {{ cr.packed_a }} LR8 ; BGT.S LR5 CR1 pack_chunk
    {%- endif %} ;;
    {% endfor %}
    DEC LR6 8 ; ADDBI LRD0 8 ;;
    BLE.S LR6 CR0 pack_end ;;
    BGE.S LR0 CR0 pack_block ;;
    SET LR0 {{ cr.lanes_lo }} ; SET LR1 {{ cr.lanes_hi }} ; INC LR7 1 ; B pack_block ;;
pack_end:
    {# Sentinel for the unconditional final-chunk prefetch. #}
    INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ cr.packed }}.H {{ cr.qf_in0 }}.L {{ cr.packed_a }} LR8 ; SET LR0 CR0 ; SET LR1 LR14 ;;
    SUB LR1 LR1 LR11 ;;
head:
    SET LR2 {{ cr.query }}.L ; SET LR3 CR0 ; SET LR4 LR0 ;;
row:
    SET LR9 CR0 ;;
tile:
    SET LR5 LR4 ; ADD LR6 LR1 LR9 ; SET LR8 {{ cr.key }}.H ; LD.MULT R0 LR5 {{ cr.packed_a }} ;;
    {% macro chunk(first) %}
    SET LR7 LR3 ; ADD LR6 LR6 LR11 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR10 ;;
    {% for j in range(16) %}
    MULT.RC.VE LR10 LR7 0 LR10 {{ cr.packed }}.H {{ cr.qf_in1 }}.L ; ACC.ADD{% if first and j == 0 %}.FIRST{% endif %}{% if j %} ; INC LR7 8 {% endif %}
    {%- if j < 15 %} ; ADD LR6 LR6 LR11 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR10
    {%- else %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.packed_a }} ; DEC LR8 1
    {%- endif %}
    {%- if first and j == 0 %} ; INC LR9 1 ; INC LR15 1 {% endif %}
    {%- if j == 15 %}{% if first %} ; BEQ LR8 CR1 chunk_end {% else %} ; BGT.S LR8 CR1 more {% endif %}{% endif %} ;;
    {% endfor %}
    {% endmacro %}
    {{ chunk(true) }}
more:
    {{ chunk(false) }}
chunk_end:
    BEQ LR9 {{ cr.ds }}.H tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; DEC LR2 1 ; INC.MODP2 LR3 CR1 3 ; BEQ LR2 CR1 head_end ;;
    BNE LR3 CR0 row ;;
    ADD LR4 LR4 {{ cr.packed }}.L ; B row ;;
head_end:
    ADD LR0 LR0 {{ cr.key }}.H ; ADD LR1 LR1 {{ cr.key }}.L ;;
    BLT.S LR0 {{ cr.packed }}.L head ;;
    DEC LR12 1 ; ADD LR13 LR13 {{ cr.batch_step }}.L ; ADD LR14 LR14 {{ cr.batch_step }}.H ; BGT.S LR12 CR1 batch ;;
    HALT ;;
