{% set B = out0_d1 %}
{% set C = out0_d2 %}
{% set batches = out0_d0 %}
{% set P = C // 16 %}
{% set W = (C + 127) // 128 %}
{% set S = 4 * B %}
{% set compensate = false %}
{% set main_qf = (cr.qf_in0 ~ '.L') if compensate else (cr.scratch_qf ~ '.H') %}
{% macro shift(reg, n) %}
    {% if n > 0 %}INC {{ reg }} {{ n }} ;{% elif n < 0 %}DEC {{ reg }} {{ -n }} ;{% endif %}
{% endmacro %}
{% macro move(lane, fmt, mask=0) %}
    MULT.VE {{ lane }} CR1 0 LR0 CR15.L {{ fmt }} ; ACC.RESHAPE LRD2 LRD4 {{ mask }} ;
{% endmacro %}

{% if C % 128 == 0 %}
// The strided view walks in0's packed stream in column order. Two
// consecutive rows cover a cyclic 128-lane window at any alignment.
    INC LR6 128 ; DEC LR10 1 ; DEC LR1 1 ;;
column:
    SET LR4 CR0 ; SET LR5 LR2 ;;
tile:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR7 LR5 CR1 ; INC LR1 1 ;;
    BGE.S LR5 LR14 no_second ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR6 ;;
no_second:
    MULT.RC.VE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; BEQ LR4 LR10 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR5 1 ; INC LR4 1 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.masks }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR9 1 ;;
    ADD LR2 LR2 LR12 ; ADD LR3 LR3 LR13 ;;
    BLT.S LR3 LR6 nowrap ;;
    DEC LR3 128 ; INC LR2 1 ;;
nowrap:
    BLT.S LR9 LR11 column ;;
    HALT ;;
{% elif B % 8 != 0 or B > 256 or C > 192 %}
// Walk the view's logical stream, skipping each physical row's padding.
// Scatter into the output row before adding its contiguous second operand.
    SET LR9 LR11 ; SET LR11 LR8 ; SET LR12 LR15 ;;
    SET LR13 CR0 ; SET LR0 CR0 ;;
    INC LR13 128 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
gather_row:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
gather_lane:
    MULT.VE LR1 CR1 0 LR2 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ;
    INC LR1 1 ; DEC LR12 1 ; DEC LR8 1 ;;
    ADDBI LRD4 1 ; INC LR6 1 ; BEQ LR12 CR0 logical_row ;;
    BLT.S LR1 LR13 gathered ;;
    B next_input ;;
logical_row:
    SET LR12 LR15 ;;
next_input:
    INC LR0 1 ; SET LR1 CR0 ;;
    BEQ LR9 CR1 maybe_last ;;
reload:
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    B gathered ;;
maybe_last:
    BNE LR8 CR0 reload ;;
gathered:
    BEQ LR8 CR0 gather_tail ;;
    BLT.S LR6 LR13 gather_lane ;;
{% macro gather_store(ds) %}
    LD.MULT R1 LR7 {{ cr.in1 }} ;;
    MULT.VE LR13 CR1 0 LR2 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ;;
{% endmacro %}
    {{ gather_store('CR15.L') }}
    B gather_row ;;
gather_tail:
    {{ gather_store(cr.masks ~ '.H') }}
    SET LR8 LR11 ; DEC LR9 1 ; BNE LR9 CR1 gather_row ;;
    HALT ;;
{% elif B <= 16 %}
// A short sequence fits in two gathers; no intermediate quantization is needed.
    SET LR10 CR0 ; SET LR14 CR0 ;;
    SET LR2 {{ cr.seq_lo }} ; SET LR3 {{ cr.seq_hi }} ;;
    ADD LR2 LR2 LR2 ; ADD LR3 LR3 LR3 ;;
    ADD LR2 LR2 LR2 ; ADD LR3 LR3 LR3 ;;
    INC LR12 {{ batches - 1 }} ;;
short_batch:
    SET LR6 CR0 ; SET LR13 CR0 ;;
    INC LR13 16 ;;
short_period:
{% macro short_column(k) %}
    SET LR15 LR10 ; SET LR4 {{ cr.seq_lo }} ; SET LR5 {{ cr.seq_hi }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {% set prev = namespace(lane=0) %}
    {% for i in range(B//8) %}
        {% set z = k*S+32*i %}
        {% set n = z+ (32 if i+1 < B//8 else S-32*i) %}
        {% set row = z//C*W+z%C//128 %}
        {% set mid = (z+16)//C*W+(z+16)%C//128 %}
        {% set nr = n//C*W+n%C//128 %}
        {% set lane = z%C%128 %}
        {{ move('LR15', cr.qf_in0 ~ '.L') }} {{ shift('LR15', lane-prev.lane) }} {% if i %}ADDBI LRD4 8 ;{% endif %}
        {% if mid != row %}
            INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
            {{ move('LR15', cr.qf_in0 ~ '.L', 4) }} {{ shift('LR15', -16-lane) }}
        {% endif %}
        {{ shift('LR6', nr-(mid if mid != row else row)) }}
        {% if i+1 < B//8 %}LD.MULT R0 LR6 {{ cr.in0 }} ;;{% else %}LD.MULT R0 LR1 {{ cr.in1 }} ;;{% endif %}
        {% set prev.lane = -16 if mid != row else lane %}
    {% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.masks }}.H {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.masks }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; {% if k+1 == P %}DEC LR13 1 ; BNE LR13 CR1 short_period ;;{% else %}INC LR14 1 ;;{% endif %}
{% endmacro %}
{% for k in range(P) %}{{ short_column(k) }}{% endfor %}
    INC LR10 1 ; BLT.S LR10 LR12 short_batch ;;
    HALT ;;
{% else %}
// Each scratch tile contains P channels of eight consecutive sequence positions.
    SET LR10 CR0 ;;
batch:
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR8 CR0 ;;
    SET LR2 {{ cr.seq_lo }} ; SET LR3 {{ cr.seq_hi }} ; SET LR14 {{ cr.counts }}.L ;;
    ADD LR2 LR2 LR2 ; ADD LR3 LR3 LR3 ;;
    ADD LR2 LR2 LR2 ; ADD LR3 LR3 LR3 ;;
group:
    SET LR15 CR0 ; SET LR13 CR0 ;;
    INC LR13 16 ;
    {% if P % 2 == 0 %}
    {% for p in range(0, P-2, 2) %}BEQ LR12 LR15 phase_{{p}} ; INC LR15 2 ;;{% endfor %}
    {% else %}
    {% for p in range(P-1) %}BEQ LR12 LR15 phase_{{p}} ; INC LR15 1 ;;{% endfor %}
    {% endif %}
{% macro phase(p) %}
phase_{{p}}:
    {% if p >= 8 %}ADD LR6 LR11 CR1{% else %}SET LR6 LR11{% endif %} ; SET LR15 LR10 ;;
tile_{{p}}:
    SET LR4 {{ cr.seq_lo }} ; SET LR5 {{ cr.seq_hi }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {% set prev = namespace(lane=0) %}
    {% for k in range(P) %}
        {% set z = 16*p + k*S %}
        {% set nz = z+S %}
        {% set row = z//C*W + z%C//128 %}
        {% set mid = (z+16)//C*W + (z+16)%C//128 %}
        {% set nr = nz//C*W + nz%C//128 %}
        {% set lane = z%C%128 %}
        {% set nl = nz%C%128 %}
        {{ move('LR15', cr.qf_in0 ~ '.L') }}
        {{ shift('LR15', lane-prev.lane) }} {% if k %}ADDBI LRD4 8 ;{% endif %}
        {% if mid != row %}
            INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
            {{ move('LR15', cr.qf_in0 ~ '.L', 4) }}
            {{ shift('LR15', -16-lane) }}
        {% endif %}
        {{ shift('LR6', nr-(mid if mid != row else row)) }}
        {% if k+1 < P %}
            LD.MULT R0 LR6 {{ cr.in0 }} ;;
        {% else %}
            ACTIVATE.QUANTIZE identity {{ cr.masks }}.L {{ main_qf }} {{ cr.tiles }} LR8 ;;
        {% endif %}
        {% set prev.lane = -16 if mid != row else lane %}
    {% endfor %}
    {% if compensate %}
    LD.MULT R0 LR8 {{ cr.tiles }} ; ADD LR7 LR8 {{ cr.plane }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.SUB ;
    ACTIVATE.QUANTIZE identity {{ cr.masks }}.L {{ cr.scratch_qf }}.L {{ cr.tiles }} LR7 ;
    {% endif %}
    INC LR8 1 ; DEC LR13 1 ; BNE LR13 CR1 tile_{{p}} ; SET LR15 LR10 ;;
    SET LR12 CR0 {% if p+2 >= P %}; INC LR11 {{ (p+2)//P*W }}{% endif %} ;;
    {% if (p+2)%P %}INC LR12 {{ (p+2)%P }} ;{% endif %}
    DEC LR14 1 ; BNE LR14 CR1 group ;;
    B emit_setup ;;
{% endmacro %}
{% if P % 2 == 0 %}
{{ phase(P-2) }}
{% for p in range(0, P-2, 2) %}{{ phase(p) }}{% endfor %}
{% else %}
{{ phase(P-1) }}
{% for p in range(P-1) %}{{ phase(p) }}{% endfor %}
{% endif %}

emit_setup:
    SET LR2 {{ cr.seq_lo }} ; SET LR3 {{ cr.seq_hi }} ; SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR15 {{ cr.plane }} ;;
    INC LR11 15 ; INC LR12 {{ batches - 1 }} ; ADD LR15 LR15 LR15 ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    INC LR14 128 ;;
tile_columns:
    SET LR7 CR0 ; SET LR9 {{ cr.counts }}.H ;;
column:
{% macro pass(block, groups, qf, residual, ds) %}
    {% if block %}ADD LR6 LR8 LR14 ;{% else %}SET LR6 LR8 ;{% endif %} SET LR4 LR2 ;;
    SET LR5 LR3 ; {% if residual %}ADD LR6 LR6 {{ cr.plane }} ;{% endif %} LD.MULT R0 LR6 {{ cr.tiles }} ;;
    {% for i in range(groups) %}
        {{ move('LR7', qf) }} {% if i %}ADDBI LRD4 8 ;{% endif %} {% if i+1 < groups %}INC LR6 16 ; LD.MULT R0 LR6 {{ cr.tiles }} ;{% endif %}
        {% if i+1 == groups %}
            {% if not compensate %}LD.MULT R0 LR1 {{ cr.in1 }} ;
            {% elif not residual %}ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_in0 }}.L {{ cr.tiles }} LR15 ;
            {% else %}LD.MULT R0 LR15 {{ cr.tiles }} ;{% endif %}
        {% endif %} ;;
    {% endfor %}
{% endmacro %}
{% for block in range((B+127)//128) %}
    {% set groups = [16, B//8-16*block]|min %}
    {% set ds = 'CR15.L' if groups == 16 else cr.masks ~ '.H' %}
    {{ pass(block, groups, main_qf, false, ds) }}
    {% if compensate %}
    {{ pass(block, groups, cr.scratch_qf ~ '.L', true, ds) }}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    {% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;
    {% if block+1 == (B+127)//128 %}INC LR7 8 ; DEC LR9 1 ; BNE LR9 CR1 column ;;{% else %};;{% endif %}
{% endfor %}
    INC LR8 1 ; BLT.S LR8 LR11 tile_columns ;;
    INC LR10 1 ; BLT.S LR10 LR12 batch ;;
    HALT ;;
{% endif %}
