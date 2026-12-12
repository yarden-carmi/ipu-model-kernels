{# Keep the two weight planes, but reduce products along the handed K lanes
   directly into the packed output lane. #}
{% set chunks = (k + 127) // 128 %}
{% set slots = ['LR0', 'LR1', 'LR2', 'LR3'] %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8
{%- endmacro %}
{% macro product(slot, first=false) %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR7 {{ full }}
{%- endmacro %}
{# A small batch fits a complete packed group in one output row. Keep
   the weights resident and prefetch the next input chunk or batch. #}
{% set packed = chunks <= 2 and out0_d0 <= 4 %}
{% macro packed_group(label, count, ds) %}
    SET LR7 CR0 ; SET LR6 CR0 ;;
    DEC LR7 1 ; INC LR6 {{ count }} ;;
{{ label }}:
    SET LR12 LR13 ; LD.MULT R0 LR13 {{ cr.in0 }} ;;
{% for b in range(out0_d0) %}
{% if bias %}
    MULT.VE LR1 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR7 {{ full }} ; INC LR7 1 ;;
{% endif %}
{% for j in range(chunks) %}
    {{ product(slots[2*j], not bias and j == 0) }}{% if not bias and j == 0 %} ; INC LR7 1{% endif %}{% if not loop.last %} ; SET LR5 LR12{% endif %} ;;
    {{ product(slots[2*j+1]) }}{% if not loop.last %} ; INC LR5 {{ j+1 }} ; LD.MULT R0 LR5 {{ cr.in0 }}{% elif b + 1 < out0_d0 %} ; ADD LR12 LR12 {{ cr.batchstep }} ; LD.MULT R0 LR12 {{ cr.in0 }}{% else %} ; ADD LR13 LR13 {{ cr.chunks }} ; DEC LR6 1 ; BLT.S CR1 LR6 {{ label }}{% endif %} ;;
{% endfor %}
{% endfor %}
    {{ store(ds) }} ; INC LR8 1 ;;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR8 CR0 ;;
    ADD LR2 LR1 LR1 ; SET LR7 CR0 ; SET LR9 CR0 ;;
    ADD LR3 LR2 LR1 ; SET LR15 CR0 ; DEC LR8 1 ;;
    DEC LR15 1 ;;
channel:
{% if bias %}
    LD.MULT R1 LR15 {{ cr.w }} ; INC LR15 1 ; SET LR10 CR0 ; SET LR13 CR0 ;;
{% else %}
    INC LR15 1 ; SET LR10 CR0 ; SET LR13 CR0 ;;
{% endif %}
{% if chunks <= 2 %}
{% for slot in slots[:2 * chunks] %}
    LD.MULT.CYCLIC LR15 {{ cr.w }} {{ slot }} ; INC LR15 1 ;;
{% endfor %}
{% endif %}
{% if packed %}
{% if out0_d1 > 32 %}
    SET LR10 CR0 ;;
    INC LR10 {{ (out0_d1-1)//32 }} ;;
packed_full:
    {{ packed_group('full_pixel', 32, cr.tails ~ '.H') }}
    DEC LR10 1 ; BLT.S CR1 LR10 packed_full ;;
{% endif %}
    {{ packed_group('tail_pixel', (out0_d1-1)%32+1, cr.tails ~ '.L') }}
{% else %}
group:
    SET LR6 CR0 ;;
pixel:
    SET LR12 LR13 ; SET LR11 CR0 ;;
batch:
    LD.MULT R0 LR12 {{ cr.in0 }} ; SET LR5 LR12 ;;
{% if bias %}
    MULT.VE LR1 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR7 {{ full }}{% if chunks > 2 %} ; SET LR14 LR15 ; SET LR4 CR0{% endif %} ;;
{% elif chunks > 2 %}
    SET LR14 LR15 ; SET LR4 CR0 ;;
{% endif %}
{% if chunks <= 2 %}
{% for j in range(chunks) %}
    {{ product(slots[2*j], not bias and j == 0) }} ;;
    {{ product(slots[2*j+1]) }}{% if not loop.last %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% else %} ; ADD LR12 LR12 {{ cr.batchstep }} ; INC LR11 1{% endif %} ;;
{% endfor %}
{% else %}
{% macro streamed(first=false) %}
    LD.MULT.CYCLIC LR14 {{ cr.w }} LR0 ; INC LR14 1 ;;
    {{ product('LR0', first) }} ; LD.MULT.CYCLIC LR14 {{ cr.w }} LR0 ; INC LR14 1 ;;
    {{ product('LR0') }} ; INC LR4 1 ;;
{%- endmacro %}
    {{ streamed(not bias) }}
chunk:
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    {{ streamed() }}
    BLT.S LR4 {{ cr.chunks }} chunk ;;
    ADD LR12 LR12 {{ cr.batchstep }} ; INC LR11 1 ;;
{% endif %}
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.width }} batch_continue ;;
    {{ store(full) }} ; INC LR8 1 ; SET LR7 CR0 ;;
batch_continue:
    BLT.S LR11 {{ cr.batches }} batch ;;
    ADD LR13 LR13 {{ cr.chunks }} ; INC LR10 1 ; INC LR6 1 ;;
    BEQ LR10 {{ cr.pixels }} channel_tail ;;
    BLT.S LR6 {{ cr.pack }} pixel ;;
{% if (32 * out0_d0) % 128 %}
    {{ store(cr.tails ~ '.H') }} ; INC LR8 1 ; SET LR7 CR0 ;;
{% endif %}
    B group ;;
channel_tail:
{% set live = ((out0_d1 - 1) % 32 + 1) * out0_d0 %}
{% if live % 128 %}
    {{ store(cr.tails ~ '.L') }} ; INC LR8 1 ; SET LR7 CR0 ;;
{% endif %}
{% set deadrows = (32 * out0_d0 + 127) // 128 - (live + 127) // 128 %}
{% if deadrows %}
    SET LR6 CR0 ;;
    INC LR6 {{ deadrows }} ;;
zero_padding_row:
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ; DEC LR6 1 ; BLT.S CR1 LR6 zero_padding_row ;;
{% endif %}
{% if chunks > 2 %}
    SET LR15 LR14 ;;
{% endif %}
{% endif %}
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.channels }} channel ;;
    HALT ;;
