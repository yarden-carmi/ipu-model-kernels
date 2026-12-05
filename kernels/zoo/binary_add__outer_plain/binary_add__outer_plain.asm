{% macro fast_chunk(last) %}
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; LD.MULT R0 LR12 {{ cr.in0 }} ; ADD LR12 LR12 {{ cr.blocks }} {% if last != 0 %}; INC LR5 1{% endif %} ;;
fast_gather_{{ last }}:
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; LD.MULT R0 LR12 {{ cr.in0 }} ; ADD LR12 LR12 {{ cr.blocks }} ; ADDBI LRD2 1 ; INC LR11 1 ; BLT.S LR11 LR13 fast_gather_{{ last }} ;;
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; LD.MULT R0 LR5 {{ cr.in1 }} ; ADDBI LRD2 1 ; SET LR11 CR0 ;;
{% if last != 5 %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT R0 LR12 {{ cr.in0 }} ; ADD LR12 LR12 {{ cr.blocks }} ;;
{% else %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR2 CR0 ; SET LR3 CR0 ;;
{% endmacro %}

{% macro add_store(ds) %}
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    SET LR13 CR0 ;;
{% for i in range(6) %}    INC LR13 128 ;;
{% endfor %}
    BNE {{ cr.in0_d2 }} LR13 row ;;
    SET LR13 CR0 ;;
    INC LR13 128 ;;
    INC LR13 128 ;;
    BNE {{ cr.in0_d1 }} LR13 row ;;
    SET LR13 CR0 ;;
    INC LR13 125 ;;
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR11 CR0 ;;
fast_row:
    ADD LR12 LR8 LR9 ;;
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
{% for i in range(6) %}
    {{ fast_chunk(i) }}
{% endfor %}
    INC LR5 1 ; INC LR6 1 ; INC LR7 1 ;;
    BEQ LR5 {{ cr.rows }} done ;;
    BEQ LR7 {{ cr.in0_d1 }} fast_batch ;;
    BLT.S LR6 LR14 fast_row ;;
    SET LR6 CR0 ; INC LR9 1 ; B fast_row ;;
fast_batch:
    ADD LR8 LR8 {{ cr.batch_stride }} ; SET LR9 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; B fast_row ;;
row:
    // A fixed d1 lane across successive in0 rows becomes one output row.
    ADD LR12 LR8 LR9 ; SET LR10 {{ cr.in0_d2 }} ;;
chunk:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR11 CR0 ;;
    SET LR13 LR10 ;;
    BLE.S LR13 LR14 chunk_size ;;
    SET LR13 LR14 ;;
chunk_size:
    SUB LR10 LR10 LR13 ; DEC LR13 1 ;;
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
    BEQ LR13 CR0 gather_last ;;
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; LD.MULT R0 LR12 {{ cr.in0 }} ; ADD LR12 LR12 {{ cr.blocks }} ;;
    DEC LR13 1 ;;
    BEQ LR13 CR0 gather_final ;;
    DEC LR13 1 ;;
gather:
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; LD.MULT R0 LR12 {{ cr.in0 }} ; ADD LR12 LR12 {{ cr.blocks }} ; ADDBI LRD2 1 ; INC LR11 1 ; BLT.S LR11 LR13 gather ;;
gather_final:
    ADDBI LRD2 1 ;;
gather_last:
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; ADD LR12 LR12 {{ cr.blocks }} ;;
    BEQ LR10 CR0 tail ;;
    {{ add_store('CR15') }}
    B chunk ;;
tail:
    {{ add_store(cr.tail) }}
    BEQ LR5 {{ cr.rows }} done ;;
    INC LR6 1 ; INC LR7 1 ;;
    BEQ LR7 {{ cr.in0_d1 }} batch ;;
    BLT.S LR6 LR14 row ;;
    SET LR6 CR0 ; INC LR9 1 ;;
    B row ;;
batch:
    ADD LR8 LR8 {{ cr.batch_stride }} ; SET LR9 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
    B row ;;
done:
    HALT ;;
