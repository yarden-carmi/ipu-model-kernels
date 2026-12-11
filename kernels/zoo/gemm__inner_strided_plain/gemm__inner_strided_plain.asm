{# The stored stream is read through the channel-major spatial view. Keep
   output channels on the lanes of the MAC, then gather the spatial columns
   from a tile of completed sums. The second scratch plane carries the error
   of the first store, so the layout conversion does not round the result
   to a single extra NX8 digit. #}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.sizes ~ '.L' %}
{% set one = cr.sizes ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set aligned = in0_d2 % 128 == 0 %}
{% set span = 128 if aligned else in0_d2 %}
{% set cursor_step = 1 if aligned else (in0_d2 + 127) // 128 %}
{% set rem = (out0_d2 * out0_d3) % span %}
{% set xstep = (out0_d2 + 127) // 128 %}
{% set yrem = out0_d3 % span %}
{% set lanes = cr.counts ~ '.H' %}
{% set packed_tail = aligned and 0 < n % 128 <= 64 %}
{% set bound = lanes if aligned else 'LR1' %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% if value <= 255 %}
{% if value %}    INC {{ reg }} {{ value }} ;;
{% endif %}
{% else %}
{% for i in range(value.bit_length()-1,-1,-1) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% if (value // 2**i) % 2 %}    INC {{ reg }} 1 ;;
{% endif %}
{% endfor %}
{% endif %}
{% endmacro %}
{% macro mac(slot='LR0', src='LR15', acc='ACC.ADD') %}MULT.RC.VE {{ slot }} {{ src }} 0 LR0 {{ full }} {{ qi }} ; {{ acc }}{% endmacro %}
{% macro weight() %}INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0{% endmacro %}
{% macro accumulate(tag, packed) %}
{{ tag }}_init:
    SET LR10 {{ cr.counts }}.L ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ;;
    {{ mac(src='CR1', acc='ACC.ADD.FIRST') }}{% if not packed %} ; {{ weight() }}{% else %} ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
    {{ mac(slot='LR1' if packed else 'LR0', src='CR1') }} ; {{ weight() }} ;;
{% if aligned and not packed %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% endif %}
{{ tag }}_tap:
{% if not aligned %}
    SET LR0 LR5 ; SET LR15 LR6 ;;
    BLT.S LR15 {{ lanes }} {{ tag }}_load ;;
{{ tag }}_chunk:
    DEC LR15 128 ; INC LR0 1 ;;
    BGE.S LR15 {{ lanes }} {{ tag }}_chunk ;;
{{ tag }}_load:
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    SET LR0 CR0 ;;
{% endif %}
    {{ mac() }}{% if not packed %} ; {{ weight() }}{% endif %} ; DEC LR10 1{% if aligned %} ; SET LR15 LR6{% endif %} ; BEQ LR10 CR1 {{ tag }}_last ;;
    {{ mac(slot='LR1' if packed else 'LR0') }} ; {{ weight() }} ; ADD LR5 LR5 {{ cr.tap_step }}{% if rem and rem <= 255 %} ; INC LR6 {{ rem }}{% endif %} ;;
{% if rem > 255 %}
    {{ number('LR15', rem) }}
    ADD LR6 LR6 LR15 ;;
{% endif %}
{% if rem %}
    {% if aligned %}
    BLT.S LR6 {{ bound }} {{ tag }}_ready ;;
    SUB LR6 LR6 {{ bound }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; B {{ tag }}_tap ;;
    {% else %}
    BLT.S LR6 {{ bound }} {{ tag }}_ready ;;
    SUB LR6 LR6 {{ bound }} ; INC LR5 {{ cursor_step }} ; B {{ tag }}_tap ;;
    {% endif %}
{{ tag }}_ready:
{% endif %}
{% if aligned %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; B {{ tag }}_tap ;;
{% else %}
    B {{ tag }}_tap ;;
{% endif %}
{{ tag }}_last:
    {{ mac(slot='LR1' if packed else 'LR0') }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.hi }} LR9 ; B residual ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
    {{ number('LR1', 64 if aligned else span) }}
    {{ number('LR13', out0_d0 - 1) }}
    DEC LR11 1 ;;
batch:
    SET LR7 CR0 ;;
    {{ number('LR12', n) }}
block:
    SET LR14 CR0 ;;
column:
    SET LR3 LR2 ; SET LR4 LR14 ; SET LR9 CR0 ;;
    DEC LR9 1 ; BLT.S LR4 {{ bound }} pixel ;;
column_chunk:
    SUB LR4 LR4 {{ bound }} ; INC LR3 {{ cursor_step }} ;;
    BGE.S LR4 {{ bound }} column_chunk ;;
pixel:
    SET LR5 LR3 ; SET LR6 LR4 ; SET LR8 LR7 ;;
{% if packed_tail %}
    {% if n > 128 %}BLT.S LR12 {{ lanes }} packed_init ;;
    {{ accumulate('full', false) }}{% endif %}
    {{ accumulate('packed', true) }}
{% else %}
    {{ accumulate('full', false) }}
{% endif %}
residual:
    LD.MULT R0 LR9 {{ cr.hi }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.lo }} LR9 ; BEQ LR9 {{ cr.height_last }} transpose ;;
    {{ number('LR15', (out0_d3 // span) * cursor_step) }}
    ADD LR3 LR3 LR15 ;;
{% if yrem %}
    {{ number('LR15', yrem) }}
    ADD LR4 LR4 LR15 ;;
    BLT.S LR4 {{ bound }} pixel ;;
    SUB LR4 LR4 {{ bound }} ; INC LR3 {{ cursor_step }} ;;
{% endif %}
    B pixel ;;

transpose:
    SET LR3 CR0 ; SET LR9 LR11 ; SET LR4 LR12 ;;
    {{ number('LR10', out0_d3 * xstep - xstep) }}
channel:
    SET LR5 CR0 ;;
    {{ number('LR6', out0_d2) }}
y_tile:
    SET LR8 LR6 ;;
    BLT.S LR6 {{ lanes }} y_start ;;
    SET LR8 {{ lanes }} ;;
y_start:
    SET LR15 CR0 ; LD.MULT R0 LR5 {{ cr.hi }} ;;
    DEC LR15 1 ;;
y:
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR15 {{ one }} ; INC LR15 1 ; LD.MULT R0 LR5 {{ cr.lo }} ; DEC LR8 1 ; BEQ LR8 CR1 y_end ;;
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR15 {{ one }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.hi }} ; B y ;;
y_end:
    SUB LR6 LR6 {{ lanes }} ; INC LR5 1 ;;
    BGE.S LR6 CR1 y_full ;;
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR15 {{ one }} ; INC LR9 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ qo }} {{ cr.out0 }} LR9 ; B next_channel ;;
y_full:
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR15 {{ one }} ; INC LR9 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR9 ; B y_tile ;;
next_channel:
    INC LR3 1 ; DEC LR4 1 ; ADD LR9 LR9 LR10 ; BEQ LR4 CR1 next_column ;;
    BLT.S LR3 {{ lanes }} channel ;;
next_column:
    {{ number('LR15', xstep) }}
    INC LR14 1 ; ADD LR11 LR11 LR15 ;;
    BLT.S LR14 {{ cr.width }} column ;;
    SUB LR11 LR9 LR10 ; SUB LR12 LR12 LR3 ;;
    BEQ LR12 CR0 next_batch ;;
    {{ number('LR8', 2 * (k + 1)) }}
    ADD LR7 LR7 LR8 ; B block ;;
next_batch:
    ADD LR2 LR2 {{ cr.batch_rows }} ; DEC LR13 1 ; BNE LR13 CR0 batch ;;
    HALT ;;
