{# Gather the token-major query view into K-major vectors, then keep a
   whole vector of query results live while streaming K. #}
{% macro pack(half) %}
    INC LR10 1 ; ACTIVATE.QUANTIZE identity {{ cr.ds }}.{{ half }} {{ cr.qf_in0 }}.L {{ cr.packed }} LR10
{%- endmacro %}
{% macro mac(first=false) %}
    INC LR9 1 ; MULT.RC.VE LR0 LR9 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro scatter(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 {{ mask }}
{%- endmacro %}
{# Mark an unused lane to keep an all-zero packed row from acquiring
   scale zero (which would decode its zero values as tiny nonzeros). #}
{% macro marked_pack() %}
    MULT.EE LR14 {{ cr.marker }} 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.ds }}.L ; {{ pack('L') }}
{%- endmacro %}
{% macro output(half) %}
    INC LR7 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7
{%- endmacro %}
{% macro small_segment(tag, advance=false) %}
    SET LR9 LR13 ; SET LR14 {{ cr.geom }}.H ; {% if advance %}ADD LR12 LR12 {{ cr.span }}.L ;{% endif %} LD.MULT R0 LR12 {{ cr.in0 }} ;;
    DEC LR14 32 ; {{ scatter(4) }} ; {% if advance %}ADD LR11 LR11 LR5 ;{% endif %} ;;
    BLT.S LR14 CR0 {{ tag }}_next ;;
{{ tag }}_group:
    ADD LR9 LR9 LR15 ; ADD LR11 LR11 LR5 ; DEC LR14 16 ; {{ scatter(4) }} ; BGT.S LR14 CR0 {{ tag }}_group ;;
{{ tag }}_next:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    {# Generate the marker source in scratch: mask lane 0 to +inf,
       clamp it to 6, then scale it down when inserting the marker. #}
    SET LR7 CR0 ; SET LR12 CR1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR12 {{ cr.marker }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ cr.ds }}.L {{ cr.qf_in0 }}.L {{ cr.packed }} LR0 ;;
    DEC LR7 1 ;;
head:
    SET LR8 LR1 ; SET LR10 CR0 ; LD.MULT R1 LR0 {{ cr.packed }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    BNE {{ cr.steps }}.L CR1 pack_plane ;;
    SET LR14 CR0 ; SET LR13 {{ cr.scatter_dst }} ;;
    INC LR14 128 ; ADD LR13 LR13 LR13 ; ADD LR15 LR5 LR5 ;;
    BGE.S {{ cr.reset }}.H LR14 pack_plane ;;
    ADD LR13 LR13 LR13 ; ADD LR15 LR15 LR15 ;;
    ADDB LRD12 LR3 ;;
small_plane:
    SET LR12 LR8 ; SET LR11 {{ cr.scatter_dst }} ;;
    {{ small_segment('s0') }}
    {{ small_segment('s1', true) }}
    {{ small_segment('s2', true) }}
    {{ small_segment('s3', true) }}
    BEQ {{ cr.ds }}.H {{ cr.ds }}.L small_full ;;
    SET LR14 {{ cr.ds }}.L ; SET LR12 {{ cr.marker }}.L ;;
    {{ marked_pack() }} ; ADD LR8 LR8 {{ cr.steps }}.L ; B small_step ;;
small_full:
    {{ pack('L') }} ; ADD LR8 LR8 {{ cr.steps }}.L ;;
small_step:
    SUB LR14 LR8 LR1 ;;
    BLT.S LR14 {{ cr.span }}.L small_plane ;;
    B compute ;;
pack_plane:
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    BGE.S {{ cr.reset }}.H LR14 generic_plane ;;
    SET LR12 LR8 ; SET LR13 {{ cr.steps }}.L ;;
fast_tile:
    SET LR11 {{ cr.scatter_dst }} ; SET LR15 {{ cr.geom }}.L ;;
fast_segment:
    SET LR9 {{ cr.scatter_dst }} ; SET LR14 CR0 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    ADD LR9 LR9 LR9 ;;
    ADD LR9 LR9 LR9 ;;
    ADDB LRD8 LR3 ; SET LR14 LR8 ;;
    SET LR8 LR14 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
    BLE.S LR14 {{ cr.geom }}.H fast_first ;;
    SET LR14 {{ cr.geom }}.H ;;
fast_first:
    DEC LR14 32 ; {{ scatter(4) }} ;;
    BLT.S LR14 CR0 fast_segment_end ;;
fast_scatter:
    ADD LR9 LR9 LR5 ;;
    ADD LR9 LR9 LR5 ;;
    ADD LR9 LR9 LR5 ;;
    ADD LR9 LR9 LR5 ; ADD LR11 LR11 LR5 ; DEC LR14 16 ; {{ scatter(4) }} ; BGT.S LR14 CR0 fast_scatter ;;
fast_segment_end:
    INC LR12 1 ; DEC LR13 1 ; DEC LR15 1 ; BNE LR13 CR1 fast_next ;;
    SUB LR12 LR12 {{ cr.steps }}.L ; SET LR13 {{ cr.steps }}.L ;;
    ADD LR12 LR12 {{ cr.span }}.L ;;
fast_next:
    BEQ LR15 CR0 fast_store ;;
    ADD LR11 LR11 LR5 ; B fast_segment ;;
fast_store:
    SUB LR14 LR12 LR8 ; BEQ {{ cr.steps }}.L CR1 fast_tail ;;
    {{ pack('L') }} ; BNE LR14 {{ cr.span }}.H fast_tile ;;
    B next_plane ;;
fast_tail:
    {{ pack('H') }} ; B next_plane ;;

{# When a four-lane gather could cross a storage boundary, resolve the
   flattened view index for every lane instead. #}
generic_plane:
    SET LR13 LR3 ; SET LR14 {{ cr.geom }}.H ;;
generic_tile:
    SET LR15 CR0 ; MULT.VE LR0 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
generic_lane:
    SET LR12 LR8 ; SET LR9 LR13 ;;
generic_head:
    BLT.S LR9 {{ cr.geom }}.H generic_chunk ;;
    SUB LR9 LR9 {{ cr.geom }}.H ; ADD LR12 LR12 {{ cr.span }}.L ; B generic_head ;;
generic_chunk:
    SET LR11 CR0 ;;
    INC LR11 128 ;;
generic_chunk_loop:
    BLT.S LR9 LR11 generic_read ;;
    DEC LR9 128 ; INC LR12 1 ; B generic_chunk_loop ;;
generic_read:
    LD.MULT R0 LR12 {{ cr.in0 }} ; SET LR11 CR0 ; SET LR12 LR9 ;;
    SET LR9 CR0 ;;
    ADDB LRD8 LR12 ; SET LR12 LR8 ;;
    ADDB LRD10 LR15 ; SET LR0 LR10 ;;
    {# Save the original low source half before the byte add. #}
    MULT.VE LR8 CR1 0 LR8 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; SET LR8 CR0 ;;
    SET LR8 LR12 ; SET LR10 LR0 ; SET LR0 CR0 ;;
    ADD LR13 LR13 {{ cr.geom }}.L ; SET LR12 CR0 ;;
    INC LR12 128 ;;
    INC LR15 1 ; DEC LR14 1 ; BEQ LR14 CR1 generic_tail ;;
    BLT.S LR15 LR12 generic_lane ;;
    {{ pack('L') }} ; B generic_tile ;;
generic_tail:
    BEQ {{ cr.ds }}.H {{ cr.ds }}.L generic_full_tail ;;
    SET LR14 {{ cr.ds }}.L ; SET LR12 {{ cr.marker }}.L ;;
    {{ marked_pack() }} ; B next_plane ;;
generic_full_tail:
    {{ pack('L') }} ;;
next_plane:
    ADD LR8 LR8 {{ cr.steps }}.L ;;
    SUB LR14 LR8 LR1 ;;
    BLT.S LR14 {{ cr.span }}.L pack_plane ;;

compute:
    SET LR10 LR4 ; SET LR8 {{ cr.kn }}.H ; ADD LR14 LR2 {{ cr.kn }}.L ;;
    SET LR0 CR0 ;;
column:
    LD.MULT R0 LR10 {{ cr.in1 }} ; SET LR13 CR0 ; SET LR11 {{ cr.steps }}.L ; INC LR0 128 ;;
    BLE.S LR14 LR0 tile ;;
    INC LR10 1 ; LD.MULT R1 LR10 {{ cr.in1 }} ;;
    DEC LR10 1 ;;
tile:
    SET LR12 LR13 ; SET LR9 LR2 ; SET LR0 CR0 ;;
    INC LR12 1 ; LD.MULT.CYCLIC LR12 {{ cr.packed }} LR0 ;;
    SET LR15 {{ cr.kn }}.L ;;
    DEC LR9 1 ; DEC LR15 2 ;;
    {{ mac(true) }} ; ADD LR12 LR12 {{ cr.steps }}.L ; LD.MULT.CYCLIC LR12 {{ cr.packed }} LR0 ; BEQ LR15 CR0 last_mac ;;
reduce:
    {{ mac() }} ; ADD LR12 LR12 {{ cr.steps }}.L ; LD.MULT.CYCLIC LR12 {{ cr.packed }} LR0 ; DEC LR15 1 ; BNE LR15 CR1 reduce ;;
last_mac:
    {{ mac() }} ; BEQ LR11 CR1 tail ;;
    B full ;;
full:
    {{ output('L') }} ; INC LR13 1 ; DEC LR11 1 ; B tile ;;
tail:
    {{ output('H') }} ; ADD LR10 LR10 {{ cr.steps }}.H ; DEC LR8 1 ; BNE LR8 CR1 column ;;
    INC LR0 128 ;;
    INC LR3 1 ; ADD LR2 LR2 {{ cr.kn }}.L ; DEC LR6 1 ; BEQ LR6 CR1 done ;;
    BLT.S LR2 LR0 head_offset_ready ;;
    DEC LR2 128 ; INC LR4 1 ;;
head_offset_ready:
    SET LR0 CR0 ; BNE LR3 {{ cr.geom }}.L head ;;
    SET LR3 CR0 ; SET LR2 {{ cr.reset }}.H ; ADD LR4 LR4 {{ cr.reset }}.L ;;
    INC.MODP2 LR2 CR0 7 ;;
    ADD LR1 LR1 {{ cr.span }}.H ; B head ;;
done:
    HALT ;;
