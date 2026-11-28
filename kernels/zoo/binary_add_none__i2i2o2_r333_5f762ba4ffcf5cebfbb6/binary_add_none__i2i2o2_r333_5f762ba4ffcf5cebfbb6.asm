{% set C = in0_d2 %}
{% set D = out0_d2 %}
{% set S = 4 * out0_d1 %}
{% set W = (D + 127) // 128 %}
{% set V = (C + 127) // 128 %}
{% set P = C // 8 %}
{% set T = D // 8 %}
{% set direct = D == 192 %}
// The packed-pair path gathers into 64 lanes. Use a wider exponent for
// those tiles so one plane can preserve mixed-scale input rows.
{% set tile_ds = cr.tail ~ '.L' if direct else 'CR15.L' %}
{% set pieces = 1 if direct else (3 if S >= 128 else 2) %}
{% set main_qf = cr.tail ~ '.H' if direct else cr.qf_in0 ~ '.L' %}
{% set rem_qf = cr.tail ~ '.H' %}
{% set limit = 'LR9' if direct else 'LR12' %}
{% macro move(reg, n) %}
{% for i in range((n if n >= 0 else -n) // 255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ reg }} 255 ;;
{% endfor %}
{% set n = n % 255 if n >= 0 else -((-n) % 255) %}
{% if n > 0 %}INC {{ reg }} {{ n }} ;{% elif n < 0 %}DEC {{ reg }} {{ -n }} ;{% endif %}
{% endmacro %}
{% macro gather_pick() %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 0 ;
{% endmacro %}

// Gather eight adjacent storage offsets for each group of eight channels.
group:
    SET LR6 LR10 ; SET LR8 CR0 ;;
    SET {{ limit }} CR0 ; SET LR15 CR0 ; SET LR14 {{ cr.seq_lo }} ;;
    ADDBI LRD14 40 ;;
    SET LR15 CR0 ;;
    INC {{ limit }} {{ T - 1 }} ; SET LR4 {{ cr.seq_lo }} ; SET LR5 {{ cr.seq_hi }} ;;
{% for p in range(P - 1) %}
    BEQ LR1 LR15 prime_{{ p }} ; INC LR15 1 ;;
{% endfor %}
    B prime_{{ P - 1 }} ;;
{% for p in range(P) %}
    {% set b = p * 8 %}
    {% set next = (b + S) % C %}
    {% set delta = (b + S) // C * V + next // 128 - b // 128 %}
    {% set prev = (b - S) % C %}
    {% set prevshift = b % 128 - prev % 128 %}
prime_{{ p }}:
    SET LR2 {{ cr.seq_lo }} ; SET LR3 {{ cr.seq_hi }} ;
    {% if p >= 16 %}INC LR6 1 ;{% endif %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {{ gather_pick() }}
    {% if b % 128 %}ADDBI LRD2 {{ b % 128 }} ;{% endif %}
    {{ move('LR6', delta) }} LD.MULT R0 LR6 {{ cr.in0 }} ; B gather_{{ next // 8 }} ;;
gather_{{ p }}:
    {{ gather_pick() }}
    {{ move('LR6', delta) }} {% if prevshift %}ADDBI LRD2 {{ prevshift }} ;{% endif %} ADDBI LRD4 8 ;
    LD.MULT R0 LR6 {{ cr.in0 }} ; BNE LR4 LR14 gather_{{ next // 8 }} ;;
    {% set drainshift = next % 128 - b % 128 %}
    {% set after = (next + S) % C %}
    {% set drainstep = (next + S) // C * V - next // 128 %}
    {{ gather_pick() }}
    {% if drainshift %}ADDBI LRD2 {{ drainshift }} ;{% endif %} ADDBI LRD4 8 ;
    ACTIVATE.QUANTIZE identity {{ tile_ds }} {{ main_qf }} {{ cr.tiles }} LR8 ;
    {{ move('LR6', drainstep) }} NOP ;;
{% if pieces > 1 %}
    LD.MULT R0 LR8 {{ cr.tiles }} ; SET LR13 LR8 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ main_qf }} ; ACC.SUB ;
    INC LR13 {{ T }} ; ACTIVATE.QUANTIZE identity {{ tile_ds }} {{ rem_qf }} {{ cr.tiles }} LR13 ;;
{% if pieces == 3 %}
    LD.MULT R0 LR13 {{ cr.tiles }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.tail }}.H ; ACC.SUB ;
    INC LR13 {{ T }} ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.tail }}.H {{ cr.tiles }} LR13 ;;
{% endif %}
{% endif %}
    BLT.S LR8 {{ limit }} prime_{{ after // 8 }} ; INC LR8 1 ; SET LR4 {{ cr.seq_lo }} ; SET LR5 {{ cr.seq_hi }} ;;
    B unpack ;;
{% endfor %}

{% macro transpose(count, qf) %}
{% for i in range(count) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ qf }} ; ACC.RESHAPE LRD2 LRD4 0 ;
    {% if loop.first %}SET LR4 {{ cr.seq_lo }} ; SET LR5 {{ cr.seq_hi }} ;{% else %}ADDBI LRD4 8 ;{% endif %}
    {% if not loop.last %}INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tiles }} ;{% endif %}
    {% if not loop.last %};;{% endif %}
{% endfor %}
{% endmacro %}
{% macro preload(delta) %}
    {{ move('LR8', delta) }} LD.MULT R0 LR8 {{ cr.tiles }} ;
{% endmacro %}
{% macro chunk(first, count, mask) %}
{% if pieces == 3 %}
    {{ transpose(count, cr.tail ~ '.H') }}
    INC LR6 1 ; ACTIVATE.QUANTIZE identity {{ mask }} {{ cr.tail }}.H {{ cr.tiles }} LR6 ;
    {{ preload(-T - count + 1) }} ;;
{% endif %}
    {{ transpose(count, rem_qf) }}
    {% if pieces == 3 %}DEC LR6 1 ;{% endif %} ACTIVATE.QUANTIZE identity {{ mask }} {{ rem_qf }} {{ cr.tiles }} LR6 ;
    {{ preload(-T - count + 1) }} ;;
    {{ transpose(count, main_qf) }}
    LD.MULT R0 LR6 {{ cr.tiles }} ;;
{% if pieces == 3 %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.tail }}.H ; ACC.ADD ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.tiles }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.tail }}.H ; ACC.ADD ; DEC LR6 1 ; LD.MULT R0 LR13 {{ cr.in1 }} ;;
{% else %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ rem_qf }} ; ACC.ADD ; LD.MULT R0 LR13 {{ cr.in1 }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ADD LR7 LR13 LR13 ;;
    ADD LR7 LR7 LR13 ;;
    INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ mask }} {{ cr.qf_out0 }}.L {{ cr.sums }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.sums }} ;;
    INC LR7 1 ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_out0 }}.L ; ACC.SUB ;
    ACTIVATE.QUANTIZE identity {{ mask }} {{ cr.tail }}.H {{ cr.sums }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.sums }} ;;
    INC LR7 1 ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.tail }}.H ; ACC.SUB ;
    ACTIVATE.QUANTIZE identity {{ mask }} {{ cr.tail }}.H {{ cr.sums }} LR7 ;
{% endmacro %}

unpack:
    SET LR2 {{ cr.stride_lo }} ; SET LR3 {{ cr.stride_hi }} ; SET LR13 LR11 ;;
{% if direct %}
// Produce A[0:128], A[128:192] + B[0:64] (disjoint lanes),
// and B[64:192] directly, without quantized intermediate sums.
{% macro segment(start, count, plane, tag, first) %}
    {% if start + plane * T %}INC LR8 {{ start + plane * T }} ;{% endif %}
    LD.MULT R0 LR8 {{ cr.tiles }} ;;
    {% for i in range(count) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ main_qf if plane == 0 else rem_qf }} ; ACC.RESHAPE LRD2 LRD4 0 ;
    {% if first and loop.first %}SET LR4 {{ cr.seq_lo }} ; SET LR5 {{ cr.seq_hi }} ;{% else %}ADDBI LRD4 8 ;{% endif %}
    {% if not loop.last %}INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tiles }} ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro lhs(tag, start) %}
    {% for plane in range(pieces - 1, -1, -1) %}
        {% if tag == 'middle' and not loop.first %}ADDBI LRD2 -4 ;{% endif %}
        {{ segment(start, 8 if tag == 'middle' else 16, plane, tag, true) }}
        {% if tag == 'middle' %}
            {% if plane %}ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ rem_qf }} {{ cr.tiles }} LR6 ;{% endif %}
            SET LR8 CR0 ;;
            ADDBI LRD2 4 ;
            {% if plane %}INC LR6 1 ;{% endif %}
            {{ segment(0, 8, plane, tag, plane != 0) }}
        {% endif %}
        {% if plane %}
            SET LR8 CR0 ; ACTIVATE.QUANTIZE identity {{ cr.tail ~ '.L' if tag == 'middle' else 'CR15.L' }} {{ rem_qf }} {{ cr.tiles }} LR6 ;;
            INC LR6 1 ;
        {% else %};;
        {% endif %}
    {% endfor %}
    {% if pieces == 1 %}LD.MULT R0 {{ 'LR0 ' ~ cr.sums if tag == 'middle' else 'LR13 ' ~ cr.in1 }} ; SET LR8 CR0 ;;
    {% elif tag != 'middle' %}DEC LR6 1 ; LD.MULT R0 LR6 {{ cr.tiles }} ;;{% endif %}
    {% for i in range(pieces - 1) %}
        {% if tag == 'middle' %}
            DEC LR6 1 ; LD.MULT R1 LR6 {{ cr.tiles }} ;;
            DEC LR6 1 ; LD.MULT R0 LR6 {{ cr.tiles }} ;;
            MULT.VE LR7 CR1 0 LR0 CR15.L {{ rem_qf }} ; ACC.ADD ;;
        {% endif %}
        MULT.VE LR0 CR1 0 LR0 CR15.L {{ rem_qf }} ; ACC.ADD ;
        {% if not loop.last and tag != 'middle' %}DEC LR6 1 ; LD.MULT R0 LR6 {{ cr.tiles }} ;;
        {% elif loop.last %}LD.MULT R0 {{ 'LR0 ' ~ cr.sums if tag == 'middle' else 'LR13 ' ~ cr.in1 }} ; SET LR8 CR0 ;;
        {% else %};;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro store_pair_row() %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ;
{% endmacro %}
    SET LR9 LR12 ; SET LR15 CR0 ; SET LR6 CR0 ;;
    INC LR15 4 ; INC LR6 {{ pieces * T }} ; SET LR7 CR0 ;;
    INC LR7 64 ; SET LR8 CR0 ;;
packed_pair:
    {{ lhs('head', 0) }}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR13 1 ;
    {{ store_pair_row() }}
    LD.MULT R0 LR13 {{ cr.in1 }} ;;
    // Clear the input tail's padding before using it in both RHS windows.
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in1 }}.L {{ cr.sums }} LR0 ;;
    {{ lhs('middle', 16) }}
    INC LR13 1 ; LD.MULT R1 LR13 {{ cr.in1 }} ;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    MULT.VE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;
    {{ store_pair_row() }}
    {{ lhs('last', 8) }}
    INC LR13 1 ; LD.MULT R1 LR13 {{ cr.in1 }} ; ADDBI LRD2 -3 ;;
    MULT.VE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;
    {{ store_pair_row() }} DEC LR15 1 ;;
    BEQ LR15 CR0 group_done ;;
    {{ move('LR13', out0_d1 * 2 - 3) }} {{ move('LR9', out0_d1 * 3 // 2 - 3) }} B packed_pair ;;
{% else %}
    SET LR9 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR14 7 ; INC LR15 3 ; SET LR6 CR0 ;;
    SET LR8 CR0 ;;
    INC LR6 {{ 3 * T }} ; {{ preload((pieces - 1) * T) }} ;;
position:
{% if W == 2 %}
    {{ chunk(0, 16, 'CR15.L') }}
    {{ preload((pieces - 1) * T + 1) }} ;;
    INC LR13 1 ;;
{% endif %}
    {{ chunk((W - 1) * 16, (D - (W - 1) * 128) // 8, cr.tail ~ '.L') }}
    {{ preload((pieces - 1) * T - T + 1) }} BEQ LR9 LR14 group_done ; ADDBI LRD2 1 ;;
    BEQ LR9 LR15 wrap_batch ; INC LR9 1 ;;
    {{ move('LR13', out0_d1 * W - (W - 1)) }} B position ;;
wrap_batch:
    {{ move('LR13', 1 - 3 * out0_d1 * W) }} B position ;;
{% endif %}
group_done:
    SET {{ limit }} CR0 ; SET LR14 CR0 ;;
    INC {{ limit }} {{ P - 1 }} ; {{ move('LR14', (out0_d1 - 2) * W) }} NOP ;;
    BEQ LR11 LR14 finish ; INC LR11 {{ 2 * W }} ;;
    BEQ LR1 {{ limit }} wrap_origin ; INC LR1 1 ; {% if direct %}INC LR12 3 ;{% endif %} ;;
    B group ;;
wrap_origin:
    SET LR1 CR0 ; INC LR10 {{ V }} ; B group ;;
finish:
{% if not direct %}
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.tail }}.H {{ cr.sums }} LR0 ;
    SET LR1 CR0 ; SET LR10 CR1 ; SET LR11 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ; SET LR9 CR0 ;;
    INC LR14 128 ; {{ move('LR15', D) }} NOP ;;
    {{ move('LR9', 4 * out0_d1 * D // 128) }} NOP ;;
// LR10 heads the padded token; LR11 is the packed row's channel offset.
packed:
    ADD LR12 LR11 LR14 ; SET LR2 LR10 ; SET LR3 LR11 ;;
    SUB LR13 LR12 LR15 ; SET LR4 CR0 ; BLT.S LR11 LR14 first_half ;;
    INC LR2 3 ; DEC LR3 128 ; B main_head ;;
first_half:
{% if W == 2 %}
    ADD LR4 LR2 CR1 ;;
    INC LR4 2 ;;
{% endif %}
main_head:
{% macro main_plane(qf, first, caller_id) %}
    LD.MULT R0 LR2 {{ cr.sums }} ;;
    LD.MULT R1 LR4 {{ cr.sums }} ;;
    MULT.VE LR3 CR1 0 LR0 CR15.L {{ qf }} ; {{ 'ACC.ADD.FIRST' if first else 'ACC.ADD' }} ; INC LR2 1 ; BEQ LR4 CR0 no_advance_{{ caller_id }} ;;
    INC LR4 1 ;;
no_advance_{{ caller_id }}:
{% endmacro %}
{% for plane in range(3) %}
    {{ main_plane(cr.qf_out0 ~ '.L' if plane == 0 else cr.tail ~ '.H', plane == 0, plane) }}
{% endfor %}
    BLT.S CR0 LR13 spill ;;
    SET LR11 LR12 ; BLT.S LR12 LR15 store_packed ;;
    SET LR11 CR0 ; INC LR10 {{ 3 * W }} ; B store_packed ;;
spill:
    INC LR10 {{ 3 * W }} ; SET LR11 LR13 ;;
    LD.MULT R0 LR0 {{ cr.sums }} ; SET LR2 LR10 ;;
{% for plane in range(3) %}
    LD.MULT R1 LR2 {{ cr.sums }} ;;
    MULT.VE LR13 CR1 0 LR0 CR15.L {{ cr.qf_out0 ~ '.L' if plane == 0 else cr.tail ~ '.H' }} ; ACC.ADD ; INC LR2 1 ;;
{% endfor %}
store_packed:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    BLT.S LR1 LR9 packed ;;
{% endif %}
    HALT ;;
