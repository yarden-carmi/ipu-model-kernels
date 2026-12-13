{% set full = cr.cuts ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro imm(reg, value) %}
    SET {{ reg }} CR0 ;;
{% if value < 0 %}    DEC {{ reg }} {{ -value }} ;;
{% elif value < 256 %}{% if value %}    INC {{ reg }} {{ value }} ;;
{% endif %}
{% else %}
    INC {{ reg }} {{ value // 256 }} ;;
{% for i in range(8) %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}
{% if value % 256 %}    INC {{ reg }} {{ value % 256 }} ;;
{% endif %}
{% endif %}
{% endmacro %}
{% macro weight() %}INC LR4 1 ; LD.MULT.CYCLIC LR4 CR0 LR0{% endmacro %}
{% macro mac() %}MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ qi }} ; ACC.ADD{% endmacro %}
{% macro store(t, ds=full, row='LR5') %}ACTIVATE.QUANTIZE {{ {'out0':act_out0|default('identity'), 'out1':act_out1|default('identity'), 'out2':act_out2|default('identity')}[t] }} {{ ds }} {{ cr['qf_' ~ t] }}.L {{ cr[t] }} {{ row }}{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ;;
    {{ imm('LR6',125) }}
row:
    SUB LR4 LR10 CR1 ; SET LR9 LR13 ;;
tile:
    {{ weight() }} ; SET LR2 LR8 ; SET LR11 LR12 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% macro chunk(label, count, bound) %}
    SUB LR3 LR0 CR1 ; {{ weight() }} ;;
{% if count > 1 %}
{{ label }}:
    {{ mac() }} ; {{ weight() }} ; INC LR3 1 ; BLT.S LR3 {{ bound }} {{ label }} ;;
{% endif %}
    {{ mac() }} ; INC LR3 1 ; INC LR2 1 ;;
{% endmacro %}
{% if k >= 128 %}
{% if k % 128 %}    BEQ LR11 CR1 tail_k ;;
{% endif %}
chunk_k:
    {{ chunk('tap',128,'LR6') }}
{% if k % 128 %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR11 1 ;;
    BNE LR11 CR1 chunk_k ;;
{% else %}
    BEQ LR11 CR1 tile_done ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR11 1 ; B chunk_k ;;
{% endif %}
{% endif %}
{% if k % 128 %}
tail_k:
    {{ imm('LR7', k % 128 - 3) }}
    {{ chunk('tail_tap',k % 128,'LR7') }}
{% endif %}
tile_done:
    BEQ LR9 CR1 last_tile ;;
    {{ store('out0') }} ; INC LR5 1 ; DEC LR9 1 ; B tile ;;
last_tile:
    {{ store('out0', cr.cuts ~ '.H') }} ; INC LR5 1 ; SET LR8 LR2 ; DEC LR14 1 ; BNE LR14 CR1 row ;;

{# Cache append: preserve the consumer's row order and only merge the last row. #}
{% macro cache_setup(prefix, groups, full_rows, projection, lane) %}
    {{ imm('LR6', groups) }}
    {{ imm('LR7', full_rows) }}
    {{ imm('LR8', lane) }}
    {{ imm('LR9', projection) }}
    SET LR4 CR0 ; SUB LR5 LR0 CR1 ;;
{{ prefix }}_group:
{% endmacro %}
{% set h1 = in1_d3 %}
{% set p1 = 128 // h1 %}
{% set merge1 = in1_d2 % p1 %}
{% set offset1 = n // 3 %}
    {{ imm('LR1',128) }}
    {{ imm('LR2',2) }}
    {{ imm('LR13',64) }}
    {{ imm('LR10',h1) }}
    {{ imm('LR11',128 - merge1 * 64) }}
    {{ imm('LR15',in1_d1) }}
    {{ cache_setup('key',in1_d0 * in1_d1,in1_d2 // p1,offset1 // 128,offset1 % 128) }}
    SET LR4 LR14 ; SET LR3 LR7 ;;
{% if in1_d2 // p1 %}
key_copy:
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
    ADD LR4 LR4 LR15 ;;
{% if h1 == 64 %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR1 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 off on_inv LR2 ; {{ store('out1') }} ; INC LR5 1 ; DEC LR3 1 ; ADD LR4 LR4 LR15 ; BNE LR3 CR1 key_copy ;;
{% else %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; {{ store('out1') }} ; INC LR5 1 ; DEC LR3 1 ; BNE LR3 CR1 key_copy ;;
{% endif %}
{% endif %}
{% if merge1 %}
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
{% endif %}
    MULT.VE LR0 {{ 'CR1' if merge1 else 'CR0' }} 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR9 {{ cr.out0 }} LR1 ; ADD LR12 LR11 LR8 ;;
{% if h1 == 64 %}
    MULT.RC.VE LR12 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.STRIDE 64 off {{ 'on_inv' if merge1 else 'on' }} {{ 'LR2' if merge1 else 'LR0' }} ; {{ store('out1') }} ; INC LR5 1 ; INC.MODP2 LR8 LR10 7 ; DEC LR6 1 ;;
    BNE LR8 CR0 key_next ;;
{% else %}
    MULT.RC.VE LR12 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; {{ store('out1') }} ; INC LR5 1 ; DEC LR6 1 ;;
{% endif %}
    INC LR9 1 ;;
key_next:
    INC LR14 1 ;;
    BNE LR6 CR0 key_group ;;

{% set offset2 = 2 * (n // 3) %}
{% set merge2 = in2_d2 % 128 %}
{% set width2 = in2_d3 %}
{% set headrows2 = (width2 + 127) // 128 %}
{% if width2 == 64 and merge2 == 127 and offset2 % 128 == 0 and out2_d2 % 128 == 0 %}
{# Exchange row/lane bits in a 128-time by 64-channel tile. The first
   pass puts adjacent times in the two halves of a scratch row. The
   following passes take even/odd lanes from adjacent scratch rows. #}
{% set blocks = out2_d2 // 128 %}
{% set qv = cr.qf_in2 ~ '.L' %}
{% macro half(h, v, dst, ra='LR0', q=qv) %}MULT.VE {{ ra }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.STRIDE 64 {{ h }} {{ v }} {{ dst }}{% endmacro %}
{% macro tmp_store() %}ACTIVATE.QUANTIZE identity {{ full }} {{ qv }} CR0 LR5{% endmacro %}
{% macro pack_times(id, count) %}
    SET LR4 LR9 ; SUB LR5 LR11 CR1 ; SET LR13 CR0 ; LD.MULT R0 LR9 {{ cr.in2 }} ;;
    INC LR13 {{ count }} ;;
{{ id }}:
    {{ half('off','on','LR0') }} ; LD.MULT R0 LR4 {{ cr.in2 }} ; ADD LR4 LR4 LR15 ; BEQ LR13 CR1 {{ id }}_last ;;
    {{ half('off','on','LR2') }} ; INC LR5 1 ; {{ tmp_store() }} ; LD.MULT R0 LR4 {{ cr.in2 }} ; ADD LR4 LR4 LR15 ; DEC LR13 1 ; B {{ id }} ;;
{{ id }}_last:
    {{ half('off','on','LR2') }} ; INC LR5 1 ; {{ tmp_store() }} {% if count == 63 %}; ADD LR4 LR4 LR15 ; LD.MULT R0 LR4 {{ cr.in2 }}{% endif %} ;;
{% endmacro %}
    {{ imm('LR1',128) }}
    {{ imm('LR2',2) }}
    {{ imm('LR6',in2_d0 * in2_d1) }}
    {{ imm('LR12',offset2 // 128) }}
    {{ imm('LR15',in2_d1) }}
    SET LR7 CR0 ; SET LR14 CR0 ; SET LR11 {{ cr.value_tile }} ;;
vt_head:
    SET LR9 LR7 ; SET LR10 LR14 ;;
    {{ imm('LR8',blocks) }}
vt_block:
{% if blocks > 1 %}
    BEQ LR8 CR1 vt_append ;;
    {{ pack_times('vt_full_pair',64) }}
    B vt_passes ;;
vt_append:
{% endif %}
    {{ pack_times('vt_tail_pair',63) }}
    {{ half('off','on','LR0') }} ; LD.MULT R1 LR12 {{ cr.out0 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qv }} ; ACC.STRIDE 64 off on LR2 ; INC LR5 1 ; {{ tmp_store() }} ;;
vt_passes:
{% macro exchange(s, p, append=false) %}
{% set src = 64 * (s % 2) %}
{% set dst = 64 - src + 32 * p %}
{% set h = 'on_inv' if p else 'on' %}
{% set label = 'vt_x' ~ s ~ '_' ~ p ~ ('_append' if append else '') %}
{% if append %}
    SET LR15 LR7 ;;
    INC.MODP2 LR15 LR0 1 ;;
    {% for i in range(6) %}ADD LR15 LR15 LR15 ;;{% endfor %}
    INC LR15 {{ 127 + 32 * p }} ;;
{% endif %}
    SET LR4 LR11 ; SET LR13 CR0 ;;
    INC LR13 32 ;;
{% if src %}    INC LR4 {{ src }} ;;{% endif %}
{% if s == 5 %}
    {{ imm('LR5',32 * p * blocks) }}
    ADD LR5 LR5 LR10 ;;
    SUB LR5 LR5 LR3 ;;
{% else %}
    SET LR5 LR11 ;;
    {{ 'INC LR5 ' ~ (dst - 1) if dst else 'DEC LR5 1' }} ;;
{% endif %}
    LD.MULT R0 LR4 CR0 ;;
{{ label }}:
    {{ half(h,'off','LR0') }} ; LD.MULT R0 LR4 CR0 ; INC LR4 1 {% if not append %}; BEQ LR13 CR1 {{ label }}_last{% endif %} ;;
{% if append %}
    {{ half(h,'off','LR2') }} ; INC LR15 1 ; BEQ LR13 CR1 {{ label }}_last ;;
{% endif %}
{% for last in [false,true] %}
{% if last %}{{ label }}_last:{% endif %}
    {% if append %}MULT.EE LR15 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD8 7{% else %}{{ half(h,'off','LR2') }}{% endif %} ; {% if s == 5 %}ADD LR5 LR5 LR3 ; {{ store('out2') }}{% else %}INC LR5 1 ; {{ tmp_store() }}{% endif %}{% if not last %} ; LD.MULT R0 LR4 CR0 ; INC LR4 1 ; DEC LR13 1 ; B {{ label }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% for s in range(5) %}
{% for p in range(2) %}    {{ exchange(s,p) }}{% endfor %}
{% endfor %}
    {{ imm('LR3',blocks) }}
    BEQ LR8 CR1 vt_final_append ;;
    {{ exchange(5,0) }}
    {{ exchange(5,1) }}
    B vt_block_done ;;
vt_final_append:
    {# Packed reshape destination: only byte 7 is used (time lane 127). #}
    {{ imm('LR9',127) }}
    {% for i in range(24) %}ADD LR9 LR9 LR9 ;;{% endfor %}
    {{ exchange(5,0,true) }}
    {{ exchange(5,1,true) }}
    {{ imm('LR15',in2_d1) }}
vt_block_done:
    INC LR10 1 ; DEC LR8 1 ;;
    BNE LR8 CR0 vt_advance ;;
    {{ imm('LR3',64 * blocks) }}
    ADD LR14 LR14 LR3 ; INC LR7 1 ; DEC LR6 1 ;;
    SET LR3 LR7 ;;
    INC.MODP2 LR3 LR0 1 ;;
    BNE LR3 CR0 vt_next_head ;;
    INC LR12 1 ;;
    B vt_next_head ;;
vt_advance:
    {{ imm('LR3',128 * in2_d1) }}
    ADD LR9 LR9 LR3 ;;
    B vt_block ;;
vt_next_head:
    BNE LR6 CR0 vt_head ;;
{% else %}
    SET LR1 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR10 128 ;;
    {{ imm('LR2',in2_d1 * headrows2) }}
    {{ imm('LR7',in2_d0 * in2_d1) }}
    {{ imm('LR8',128 + offset2 % 128) }}
    {{ imm('LR9',offset2 // 128) }}
    {{ imm('LR15',width2) }}
    SUB LR5 LR0 CR1 {% if offset2 % 128 %}; LD.MULT R1 LR9 {{ cr.out0 }}{% endif %} ;;
value_head:
    SET LR6 CR0 ;;
{# Read the strided view from its flattened storage. Each output row gathers
   one channel over time; the new token fills the last live lane directly. #}
{% macro scatter() %}MULT.EE LR6 CR1 0 LR0 {{ full }} {{ cr.qf_in2 }}.L ; ACC.RESHAPE LRD10 LRD12 7{% endmacro %}
{% macro gather(prefix, count, save=false) %}
    SET LR13 CR0 ; LD.MULT R0 LR4 {{ cr.in2 }} ;;
    {{ scatter() }} ; ADD LR4 LR4 LR2 {% if count > 1 %}; LD.MULT R0 LR4 {{ cr.in2 }}{% endif %} ;;
{% if count > 2 %}
    {{ imm('LR3',count - 2) }}
{{ prefix }}_time:
    {{ scatter() }} ; ADDBI LRD12 1 ; ADD LR4 LR4 LR2 ; DEC LR3 1 ; LD.MULT R0 LR4 {{ cr.in2 }} ; BNE LR3 CR1 {{ prefix }}_time ;;
{% endif %}
{% if count > 1 %}
    {{ scatter() }} ; ADDBI LRD12 1 ; ADD LR4 LR4 LR2 {% if save %}; {{ store('out2') }} ; INC LR5 1{% endif %} ;;
{% endif %}
{% endmacro %}
value_loop:
    BNE LR8 LR10 value_loaded ;;
    LD.MULT R1 LR9 {{ cr.out0 }} ;;
value_loaded:
    SET LR4 LR1 ; SET LR12 CR0 ;;
{% if in2_d2 >= 128 %}
    {{ imm('LR14',in2_d2 // 128) }}
value_full:
    {{ gather('full',128,true) }}
    DEC LR14 1 ; BNE LR14 CR1 value_full ;;
{% endif %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; SET LR13 CR0 ;;
{% if merge2 %}
    {{ gather('partial',merge2) }}
{% endif %}
    MULT.EE LR8 CR1 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD10 LRD12 7 ; {{ store('out2') }} ; INC LR5 1 {% if merge2 %}; ADDBI LRD12 1{% endif %} ;;
    INC LR8 1 ; INC LR6 1 ;;
    SUB LR3 LR8 LR10 ;;
    INC.MODP2 LR3 LR0 7 ;;
    BNE LR3 CR0 value_channel_next ;;
    SET LR8 LR10 ; INC LR9 1 ;;
value_channel_next:
    BNE LR6 LR15 value_loop ;;
    INC LR1 {{ headrows2 }} ; DEC LR7 1 ; BNE LR7 CR1 value_head ;;
{% endif %}
done:
    HALT ;;
