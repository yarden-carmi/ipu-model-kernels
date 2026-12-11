{% set width = out0_d3 %}
{% set pack = 2 if width <= 64 else 1 %}
{% set span = [width, 128] | min %}
{% set wide = width > 128 %}
{% set fast = in0_d2 % 128 == 0 and width <= 113 %}
{% set stripes = (width + 127) // 128 %}
{% set tail = (width - 1) % 128 + 1 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.sizes ~ '.L' %}
{% set live = cr.sizes ~ '.H' %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for i in range(value.bit_length()-1,-1,-1) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% if (value // 2**i) % 2 %}    INC {{ reg }} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro advance(row, lane, rows, delta, tag) %}
    ADD {{ row }} {{ row }} {{ rows }}{% if delta %} ; INC {{ lane }} {{ delta }}{% endif %} ;;
    BLT.S {{ lane }} {{ cr.bound }}.L {{ tag }} ;;
    INC {{ row }} 1 ; DEC {{ lane }} 128 ;;
{{ tag }}:
{% endmacro %}
{% macro logical_advance(row, col, step, tag) %}
    {{ number('LR9', step % in0_d2) }}
    {{ number('LR10', (step // in0_d2) * ((in0_d2 + 127) // 128)) }}
    ADD {{ row }} {{ row }} LR10 ; ADD {{ col }} {{ col }} LR9 ;;
    BLT.S {{ col }} {{ cr.seq0 }} {{ tag }} ;;
    ADD {{ row }} {{ row }} {{ cr.seq1 }} ; SUB {{ col }} {{ col }} {{ cr.seq0 }} ;;
{{ tag }}:
{% endmacro %}
{% macro load() %}LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1{% endmacro %}
{% macro bias_mac(first=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD{% if first %}.FIRST{% endif %} ; {{ load() }} ;;
{% endmacro %}
{% macro mac(slot, idx, next='') %}
    MULT.RC.VE {{ slot }} {{ idx }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD{% if next %} ; {{ next }}{% endif %} ;;
{% endmacro %}
{% macro reshape(count, step, copy) %}
    MULT.RC.VE LR12 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD8 LRD10 {{ 8-count }}{% if step %} ; ADDBI LRD8 {{ step }}{% endif %}{% if copy %} ; ADDBI LRD10 {{ copy }}{% endif %} ;;
{% endmacro %}
{% macro scalar_gather(tag, dst=0) %}
    SET LR8 CR0 ; SET LR9 LR4 ; SET LR11 LR5 ;;
    SET LR10 LR5 {% if dst %}; INC LR8 {{ dst }}{% endif %} ;;
    {{ number('LR13', span + dst) }}
{% if wide and tail != 128 %}
    BNE LR12 CR1 {{ tag }}_next ;;
    DEC LR13 {{ 128-tail }} ;;
{% endif %}
{{ tag }}_next:
    BLT.S LR10 {{ cr.bound }}.L {{ tag }}_load ;;
    INC LR9 1 ; DEC LR10 128 ; B {{ tag }}_next ;;
{{ tag }}_load:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.EE LR10 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR8 {{ cr.tap_rows }}.L ; INC LR11 1 ;;
    INC LR8 1 ; INC LR10 1 ;;
    BEQ LR8 LR13 {{ tag }}_done ;;
    BNE LR11 {{ cr.seq0 }} {{ tag }}_next ;;
    SET LR11 CR0 ; SET LR10 CR0 ; INC LR9 1 ; B {{ tag }}_load ;;
{{ tag }}_done:
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
batch:
    SET LR2 LR1 ; SET LR3 CR0 ; SET LR14 {{ cr.groups }} ;;
{% if wide %}{{ number('LR12', stripes) }}{% endif %}
group:
    SET LR4 LR2 ; SET LR5 LR3 ; SET LR6 CR0 ;;
    SET LR7 {{ cr.k }} ;;
align:
{% if fast %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR12 {{ cr.bound }}.L ; SET LR13 LR4 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    SET LR8 LR5 ;;
    INC LR8 {{ span }} ;;
    BLE.S LR8 {{ cr.bound }}.L window_ready ;;
    INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR12 ;;
window_ready:
    SET LR12 LR5 ; SET LR8 {{ cr.seq0 }} ;;
    INC.MODP2 LR12 CR0 4 ; SET LR9 {{ cr.seq1 }} ;;
    ADDB LRD8 LR12 ; SUB LR12 LR5 LR12 ;;
{% macro gather(dst) %}
    SET LR10 {{ cr.seq0 }} ; SET LR11 {{ cr.seq1 }} ;;
{% for i in range((span + 7) // 8) %}
{% set count = [span - 8*i, 8] | min %}
{% set step = (8 if i else 0) + count - 8 %}
    {{ reshape(count, step, step + (dst if not i else 0)) }}
{% endfor %}
{% endmacro %}
    {{ gather(0) }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.tmp }} LR6 ;;
{% if pack == 2 %}
    MULT.RC.VE LR12 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR8 {{ cr.seq0 }} ; SET LR9 {{ cr.seq1 }} ; INC LR6 1 ;;
    SET LR13 LR5 ;;
    INC.MODP2 LR13 CR0 4 ;;
    ADDB LRD8 LR13 ;;
    {{ gather(span) }}
    ACTIVATE.QUANTIZE identity {{ live }} {{ qi }} {{ cr.tmp }} LR6 ;;
{% endif %}
{% else %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    {{ scalar_gather('first') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.tmp }} LR6 ;;
{% if pack == 2 %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR6 1 ;;
    {{ scalar_gather('second', span) }}
    ACTIVATE.QUANTIZE identity {{ live }} {{ qi }} {{ cr.tmp }} LR6 ;;
{% endif %}
{% endif %}
    INC LR6 1 ; DEC LR7 1 ; BEQ LR7 CR1 aligned ;;
{% if fast %}
    {{ advance('LR4', 'LR5', cr.tap_rows, (out0_d2 * width) % 128, 'tap_ready') }}
{% else %}
    {{ logical_advance('LR4', 'LR5', out0_d2 * width, 'tap_ready') }}
{% endif %}
    B align ;;
aligned:
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.tmp }} LR6 ;;
{% if pack == 2 %}
    INC LR6 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.tmp }} LR6 ;;
{% endif %}
    SET LR4 CR0 ; SET LR7 {{ cr.pairs }} ;;
    DEC LR4 1 ;;
pair:
    SET LR5 CR0 ; SET LR6 {{ cr.k }} ; {{ load() }} ;;
    {{ bias_mac(true) }}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR0 ;;
    SET LR8 {{ cr.bound }}.L{% if pack == 2 %} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR8{% endif %} ;;
block:
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR10 128 ; INC LR11 64{% if pack == 2 %} ; SET LR12 CR0{% endif %} ;;
    {% if pack == 2 %}INC LR12 192 ; {% endif %}{{ load() }} ;;
    INC LR4 1 ; LD.MULT R1 LR4 {{ cr.w }} ;;
tap:
    {{ mac('LR0', 'LR9') }}
{% if pack == 2 %}
    {{ mac('LR0', 'LR10', 'INC LR5 1 ; LD.MULT.CYCLIC LR5 ' ~ cr.tmp ~ ' LR0 ; INC LR9 1') }}
    {{ mac('LR8', 'LR11', 'INC LR10 1') }}
    {{ mac('LR8', 'LR12', 'INC LR11 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 ' ~ cr.tmp ~ ' LR8 ; DEC LR6 1 ; BEQ LR6 CR1 last') }}
    INC LR12 1 ; BLT.S LR9 {{ cr.bound }}.H tap ;;
{% else %}
    {{ mac('LR0', 'LR10', 'INC LR5 1 ; LD.MULT.CYCLIC LR5 ' ~ cr.tmp ~ ' LR0 ; INC LR9 1 ; DEC LR6 1 ; BEQ LR6 CR1 last') }}
    INC LR10 1 ; BLT.S LR9 {{ cr.bound }}.H tap ;;
{% endif %}
    B block ;;
last:
{% if wide and tail != 128 %}
    BEQ LR12 CR1 tail_store ;;
    {{ store(full) }}
    B stored ;;
tail_store:
{% endif %}
    {{ store(live) }}
stored:
    {% if wide %}ADD LR15 LR15 {{ cr.tap_rows }}.H{% else %}INC LR15 1{% endif %} ; DEC LR7 1 ; BNE LR7 CR1 pair ;;
{% if wide %}
    BEQ LR12 CR1 stripe_end ;;
    {{ number('LR4', ((n + pack - 1) // pack)*stripes - 1) }}
    SUB LR15 LR15 LR4 ; DEC LR12 1 ;;
    {{ logical_advance('LR2', 'LR3', 128, 'stripe_ready') }}
    DEC LR14 1 ; B group ;;
stripe_end:
    {{ number('LR4', stripes - 1) }}
    SUB LR15 LR15 LR4 ;;
    {{ number('LR12', stripes) }}
{% endif %}
    DEC LR14 1 ; BEQ LR14 CR1 batch_end ;;
{% if fast %}
    INC LR3 {{ span }} ;;
    BLT.S LR3 {{ cr.bound }}.L group_no_carry ;;
    INC LR2 1 ; DEC LR3 128 ;;
group_no_carry:
{% else %}
    {{ logical_advance('LR2', 'LR3', tail, 'group_no_carry') }}
{% endif %}
    B group ;;
batch_end:
{% if out0_d0 > 1 %}
    {% set batch_rows = in0_d1 * ((in0_d2 + 127) // 128) %}
    {{ number('LR4', batch_rows) }}
    {{ number('LR5', batch_rows * out0_d0) }}
    ADD LR1 LR1 LR4 ;;
    BLT.S LR1 LR5 batch ;;
{% endif %}
    HALT ;;
