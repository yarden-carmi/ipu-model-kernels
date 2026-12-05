    SET LR9 CR1 ;;
    INC LR9 1 ;;
    BNE LR12 CR1 packed_start ;;
    BEQ LR9 {{ cr.key }}.H direct_start ;;
packed_start:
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
    INC LR8 1 ; MULT.RC.VE LR10 CR0 0 LR10 {{ cr.packed }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.packed }}.H {{ cr.ds }}.H {{ cr.packed_a }} LR8 ;;
    SET LR6 CR0 ;;
    INC LR6 128 ;;
    LD.MULT.CYCLIC LR8 {{ cr.packed_a }} LR6 ;;
    INC LR8 1 ;;
    SET LR9 {{ cr.packed }}.H ;;
    DEC LR9 127 ;;
    BNE LR9 {{ cr.ds }}.L no_vector_tail ;;
    SET LR0 LR13 ; SET LR1 LR14 ; SET LR2 LR15 ;;
    SET LR3 CR0 ;;
vector_tail_head:
    SET LR9 {{ cr.query }}.L ;;
vector_tail_chunk:
    SET LR4 LR0 ; ADD LR5 LR1 LR11 ; SET LR6 {{ cr.key }}.H ;;
    DEC LR5 1 ;;
    ADD LR6 LR6 LR6 ;;
    ADD LR6 LR6 LR6 ;;
    ADD LR6 LR6 LR6 ;;
    ADD LR6 LR6 LR6 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR10 ;;
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.RC.VE LR10 LR10 0 LR10 {{ cr.packed }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR4 LR4 {{ cr.query }}.H ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR10 ; DEC LR6 1 ; B vector_tail_key ;;
vector_tail_reduce:
    MULT.RC.VE LR10 LR10 0 LR10 {{ cr.packed }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR4 LR4 {{ cr.query }}.H ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR10 ; DEC LR6 1 ;;
vector_tail_key:
    ADD LR5 LR5 LR11 ; LD.MULT R0 LR5 {{ cr.in1 }} ; BGT.S LR6 CR1 vector_tail_reduce ;;
    {# Preserve the low bits of the vector sum in a second scratch row
       before broadcasting each query's result into its singleton store. #}
    MULT.RC.VE LR10 LR10 0 LR10 {{ cr.packed }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.packed }}.H {{ cr.ds }}.H {{ cr.packed_a }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.packed_a }} LR10 ;;
    MULT.RC.VE LR10 CR1 0 LR10 {{ cr.packed }}.H {{ cr.ds }}.H ; ACC.SUB ; INC LR8 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.packed }}.H {{ cr.ds }}.H {{ cr.packed_a }} LR8 ;;
    SET LR4 {{ cr.qf_out0 }}.L ;;
    BNE LR4 {{ cr.qf_in0 }}.L vector_tail_precise ;;
    LD.MULT R1 LR8 {{ cr.packed_a }} ; SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR8 1 ; LD.MULT R0 LR8 {{ cr.packed_a }} ; SET LR7 LR9 ;;
    INC LR6 128 ;;
    BLT.S LR7 LR6 vector_tail_scatter ;;
    SET LR7 LR6 ;;
vector_tail_scatter:
    MULT.EE LR4 CR1 0 LR10 {{ cr.packed }}.H {{ cr.ds }}.H ; ACC.ADD.FIRST ; ADD LR5 LR4 LR6 ;;
    MULT.EE LR5 CR1 0 LR10 {{ cr.packed }}.H {{ cr.ds }}.H ; ACC.ADD ; INC LR4 1 ;;
    {# Cancel the tiny reconstruction residue of an all-zero NX8 row. #}
    MULT.RC.VE LR6 {{ cr.batch_step }} 0 LR10 {{ cr.packed }}.H {{ cr.ds }}.H ; ACC.ADD ;;
    MULT.RC.VE LR6 {{ cr.batch_step }} 0 LR10 {{ cr.packed }}.H {{ cr.ds }}.H ; ACC.SUB ; ADD LR2 LR2 LR11 ; DEC LR7 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BGT.S LR7 CR1 vector_tail_scatter ;;
vector_tail_next:
    SUB LR9 LR9 LR6 ;;
    BLE.S LR9 CR0 vector_tail_head_end ;;
    INC LR0 1 ; B vector_tail_chunk ;;
vector_tail_precise:
    {# The finer output grid needs one more residual component. #}
    LD.MULT.CYCLIC LR8 {{ cr.packed_a }} LR10 ;;
    MULT.RC.VE LR10 CR1 0 LR10 {{ cr.packed }}.H {{ cr.ds }}.H ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ cr.packed }}.H {{ cr.ds }}.H {{ cr.packed_a }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.packed_a }} LR10 ;;
    DEC LR8 1 ; LD.MULT R1 LR8 {{ cr.packed_a }} ; SET LR6 CR0 ;;
    DEC LR8 1 ; LD.MULT R0 LR8 {{ cr.packed_a }} ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR6 128 ; SET LR7 LR9 ;;
    BLT.S LR7 LR6 vector_tail_scatter_precise ;;
    SET LR7 LR6 ;;
vector_tail_scatter_precise:
    MULT.RC.VE LR10 CR1 0 LR10 {{ cr.packed }}.H {{ cr.ds }}.H ; ACC.RESHAPE LRD4 LRD6 7 ;;
    MULT.EE LR4 CR1 0 LR10 {{ cr.packed }}.H {{ cr.ds }}.H ; ACC.ADD ;;
    MULT.EE LR4 CR1 0 LR10 {{ cr.packed }}.H {{ cr.ds }}.H ; ACC.ADD ; INC LR4 128 ;;
    MULT.RC.VE LR6 {{ cr.batch_step }} 0 LR10 {{ cr.packed }}.H {{ cr.ds }}.H ; ACC.ADD ; DEC LR4 128 ;;
    MULT.RC.VE LR6 {{ cr.batch_step }} 0 LR10 {{ cr.packed }}.H {{ cr.ds }}.H ; ACC.SUB ; ADD LR2 LR2 LR11 ; DEC LR7 1 ; ADDBI LRD4 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BGT.S LR7 CR1 vector_tail_scatter_precise ;;
    B vector_tail_next ;;
vector_tail_head_end:
    INC LR0 1 ;;
    SUB LR0 LR0 {{ cr.query }}.H ; SET LR6 {{ cr.key }}.H ;;
    ADD LR6 LR6 LR6 ;;
    ADD LR6 LR6 LR6 ;;
    ADD LR6 LR6 LR6 ;;
    ADD LR6 LR6 LR6 ;;
vector_tail_advance:
    ADD LR0 LR0 {{ cr.query }}.H ; DEC LR6 1 ; BGT.S LR6 CR1 vector_tail_advance ;;
    ADD LR1 LR1 {{ cr.key }}.L ; ADD LR3 LR3 {{ cr.key }}.H ;;
    BLT.S LR3 {{ cr.packed }}.L vector_tail_head ;;
no_vector_tail:
    {# Stream one key tile across the queries. Pin the first K row of
       the last three chunks, freeing each chunk boundary to load A.
       R1 retains the first A chunk across all eight queries in a group. #}
    BNE LR12 CR1 generic_tiles ;;
    SET LR5 {{ cr.packed }}.H ; SET LR6 CR1 ; SET LR9 CR1 ;;
    DEC LR5 127 ; INC LR6 2 ; INC LR9 3 ;;
    BNE LR5 {{ cr.ds }}.L generic_tiles ;;
    BNE LR11 LR6 generic_tiles ;;
    BNE LR9 {{ cr.key }}.H generic_tiles ;;
    SET LR0 CR0 ; SET LR1 LR14 ; DEC LR15 2 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR14 CR0 ;;
    INC LR8 128 ; INC LR9 128 ; INC LR14 128 ;;
    INC LR9 128 ; INC LR14 128 ;;
    INC LR14 128 ;;
fast_head:
    {% macro full_tile(t) %}
    SET LR2 {{ cr.query }}.L ; SET LR3 CR0 ; SET LR4 LR0 ;;
    ADD LR6 LR1 LR11 ;;
    {# The specialized dispatch guarantees a key row stride of three. #}
    INC LR6 45 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR8 ;;
    INC LR6 48 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR9 ;;
    INC LR6 48 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR14 ;;
    LD.MULT R1 LR4 {{ cr.packed_a }} ;;
    B fast_prime_{{ t }} ;;
fast_group_{{ t }}:
    ADD LR4 LR4 {{ cr.packed }}.L ; LD.MULT R1 LR4 {{ cr.packed_a }} ; B fast_compute_{{ t }} ;;
fast_prime_{{ t }}:
    SET LR5 LR4 ; SET LR6 LR1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR10 ;;
fast_compute_{{ t }}:
    {% for c in range(4) %}
    {% for j in range(16) %}
    MULT.RC.VE {{ ['LR10','LR8','LR9','LR14'][c] if j == 0 else 'LR10' }} LR7 0 LR10 {{ cr.packed }}.H {{ cr.qf_in1 }}.L ; ACC.ADD{% if c == 0 and j == 0 %}.FIRST{% endif %}
    {%- if j %} ; INC LR7 8 {% elif c == 0 %} ; ADD LR7 LR3 LR8 {% else %} ; SET LR7 LR3 {% endif %}
    {%- if c == 0 and j == 1 %} ; SET LR5 LR4 {% endif %}
    {%- if c == 3 and j == 1 %} ; INC.MODP2 LR3 CR1 3 {% endif %}
    {%- if c == 3 and j == 2 %} ; DEC LR2 1 {% endif %}
    {%- if c == 3 and j == 14 %} ; BEQ LR2 CR0 fast_last_{{ t }} {% endif %}
    {%- if j < 15 %} ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR10 ; ADD LR6 LR6 LR11
    {%- elif c < 3 %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.packed_a }} ; ADD LR6 LR6 LR11
    {%- else %} ; ADD LR15 LR15 LR11 ; SET LR6 LR1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR10 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; BNE LR3 CR0 fast_compute_{{ t }}
    {%- endif %} ;;
    {% endfor %}
    {% endfor %}
    B fast_group_{{ t }} ;;
fast_last_{{ t }}:
    MULT.RC.VE LR10 LR7 0 LR10 {{ cr.packed }}.H {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR7 8 ; ADD LR15 LR15 LR11 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ;;
    {% endmacro %}
    {{ full_tile(0) }}
    SET LR7 {{ cr.query }}.L ; INC LR1 1 ;;
    ADD LR7 LR7 LR7 ;;
    ADD LR7 LR7 {{ cr.query }}.L ;;
    DEC LR7 1 ;;
    SUB LR15 LR15 LR7 ;;
    {{ full_tile(1) }}
    ADD LR0 LR0 {{ cr.key }}.H ; ADD LR1 LR1 {{ cr.key }}.L ;;
    DEC LR1 1 ; DEC LR15 1 ;;
    BLT.S LR0 {{ cr.packed }}.L fast_head ;;
    HALT ;;
generic_tiles:
    SET LR0 CR0 ; SET LR1 LR14 ;;
    SUB LR1 LR1 LR11 ;;
head:
    SET LR2 {{ cr.query }}.L ; SET LR3 CR0 ; SET LR4 LR0 ;;
row:
    SET LR9 CR0 ;;
tile:
    SET LR5 {{ cr.packed }}.H ;;
    DEC LR5 127 ;;
    BNE LR5 {{ cr.ds }}.L normal_tile ;;
    INC LR9 1 ;;
    BEQ LR9 LR11 skip_tail_tile ;;
    DEC LR9 1 ;;
normal_tile:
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
    BEQ LR9 LR11 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; DEC LR2 1 ; INC.MODP2 LR3 CR1 3 ; BEQ LR2 CR1 head_end ;;
    B after_tail ;;
skip_tail_tile:
    INC LR15 1 ; DEC LR2 1 ; INC.MODP2 LR3 CR1 3 ; BEQ LR2 CR1 head_end ;;
after_tail:
    BNE LR3 CR0 row ;;
    ADD LR4 LR4 {{ cr.packed }}.L ; B row ;;
head_end:
    ADD LR0 LR0 {{ cr.key }}.H ; ADD LR1 LR1 {{ cr.key }}.L ;;
    BLT.S LR0 {{ cr.packed }}.L head ;;
batch_end:
    DEC LR12 1 ; ADD LR13 LR13 {{ cr.batch_step }}.L ; ADD LR14 LR14 {{ cr.batch_step }}.H ; BGT.S LR12 CR1 batch ;;
    HALT ;;

{# Direct path for short reductions, avoiding a lossy scratch transpose. #}
direct_start:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ; SET LR14 CR0 ;;
    SET LR15 {{ cr.key }}.H ;;
    ADD LR15 LR15 LR15 ;;
    ADD LR15 LR15 LR15 ;;
    ADD LR15 LR15 LR15 ;;
    ADD LR15 LR15 LR15 ;;
    SET LR3 CR0 ; SET LR12 LR15 ;;
direct_stride:
    ADD LR3 LR3 {{ cr.query }}.H ; DEC LR12 1 ; BGT.S LR12 CR1 direct_stride ;;
direct_head:
    SET LR4 CR0 ; SET LR5 LR1 ; SET LR13 CR0 ;;
direct_row:
    SET LR6 CR0 ;;
direct_tile:
    ADD LR7 LR2 LR6 ; SET LR9 LR15 ; SET LR12 LR5 ;;
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.packed }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR12 LR12 {{ cr.query }}.H ; LD.MULT R0 LR12 {{ cr.in0 }} ; DEC LR9 1 ; B direct_next ;;
direct_inner:
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.packed }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR12 LR12 {{ cr.query }}.H ; LD.MULT R0 LR12 {{ cr.in0 }} ; DEC LR9 1 ;;
direct_next:
    ADD LR7 LR7 LR11 ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; BNE LR9 CR1 direct_inner ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.packed }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    INC LR6 1 ;;
    BEQ LR6 LR11 direct_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; B direct_tile ;;
direct_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; INC LR4 1 ; INC.MODP2 LR13 CR1 7 ;;
    BNE LR13 CR0 direct_same_row ;;
    INC LR5 1 ;;
direct_same_row:
    BLT.S LR4 {{ cr.query }}.L direct_row ;;
    ADD LR1 LR1 LR3 ; ADD LR2 LR2 {{ cr.key }}.L ; ADD LR14 LR14 {{ cr.key }}.H ;;
    BLT.S LR14 {{ cr.packed }}.L direct_head ;;
    HALT ;;
