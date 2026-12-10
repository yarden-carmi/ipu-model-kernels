{% macro literal(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for shift in [24, 16, 8, 0] if value // (2 ** shift) %}
    {% if not loop.first %}
    {% for i in range(8) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
    {% endfor %}
    {% endif %}
    {% if (value // (2 ** shift)) % 256 %}
    INC {{ reg }} {{ (value // (2 ** shift)) % 256 }} ;;
    {% endif %}
    {% endfor %}
{% endmacro %}
{% macro indices() %}
    SET LR8 {{ cr.index_lo }} ; SET LR9 {{ cr.index_hi }} ; SET LR10 {{ cr.index_lo }} ;;
    SET LR11 {{ cr.index_hi }} ; ADDB LRD8 LR7 ;;
    ADDB LRD10 LR12 ;;
{% endmacro %}
{% macro store(ds=cr.ds_full ~ '.L') %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 CR0 ;;
scale_loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.out0_d3 }} scale_loop ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;
    INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    ACTIVATE.QUANTIZE rsqrt {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
    SET LR1 CR0 ; SET LR4 CR0 ;;
batch:
    SET LR2 LR1 ; SET LR3 CR0 ;;
head:
    SET LR14 {{ cr.out0_d2 }} ; SET LR5 LR2 ;;
group:
    SET LR15 CR0 ; SET LR12 CR0 ;;
token:
    SET LR6 {{ cr.out0_d3 }} ; SET LR7 LR3 ; SET LR13 LR5 ;;
load:
    LD.MULT R0 LR13 {{ cr.in0 }} ;;
scatter:
    # Choose a length bounded by the token tail and both physical rows.
    SET LR11 CR0 ; SET LR8 CR0 ;;
    INC LR8 128 ; INC LR11 8 ;;
    SUB LR9 LR8 LR7 ; SUB LR10 LR8 LR12 ;;
    BGE.S LR6 LR11 token_fits ;;
    SET LR11 LR6 ;;
token_fits:
    BGE.S LR9 LR11 src_fits ;;
    SET LR11 LR9 ;;
src_fits:
    BGE.S LR10 LR11 dst_fits ;;
    SET LR11 LR10 ;;
dst_fits:
    # Test the full eight-lane move first; only boundary fragments need dispatch.
    SET LR8 CR0 ;;
    INC LR8 8 ;;
    BEQ LR11 LR8 move_8 ;;
    SET LR8 CR1 ;;
    {% for n in range(1, 7) %}
    BEQ LR11 LR8 move_{{ n }} ; INC LR8 1 ;;
    {% endfor %}
    {% for n in [7, 1, 2, 3, 4, 5, 6, 8] %}
move_{{ n }}:
    {{ indices() }}
    {% if n != 8 %}
    ADDBI LRD8 {{ n-8 }} ; ADDBI LRD10 {{ n-8 }} ;;
    {% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 {{ 8-n }} ; INC LR7 {{ n }} ; INC LR12 {{ n }} ; DEC LR6 {{ n }}{% if n != 8 %} ; BNE CR0 CR1 moved{% endif %} ;;
    {% endfor %}
moved:
    SET LR8 CR0 ;;
    INC LR8 128 ;;
    BLT.S LR12 LR8 row_open ;;
    {{ store() }}
    SET LR12 CR0 ;;
row_open:
    BEQ LR6 CR0 token_done ;;
    BLT.S LR7 LR8 scatter ;;
    SET LR7 CR0 ; INC LR13 1 ; BNE CR0 CR1 load ;;
token_done:
    ADD LR5 LR5 {{ cr.token_stride }} ; INC LR15 1 ; DEC LR14 1 ;;
    SET LR8 CR0 ;;
    INC LR8 9 ;;
    BEQ LR14 CR0 group_done ;;
    BLT.S LR15 LR8 token ;;
group_done:
    BEQ LR12 CR0 pad ;;
    BEQ LR14 CR0 final_tail ;;
    {{ store(cr.tails ~ '.L') }}
    BNE CR0 CR1 pad ;;
final_tail:
    {{ store(cr.tails ~ '.H') }}
pad:
    SET LR13 CR0 ;;
    {% for n in range(1, 10) %}
    {% set rows = ((9*out0_d3+511)//512)*4 - (n*out0_d3+127)//128 %}
    {{ literal('LR6', rows) }}
    INC LR13 1 ;;
    BEQ LR15 LR13 pad_rows ;;
    {% endfor %}
pad_rows:
    BEQ LR6 CR0 padded ;;
zero_row:
    {{ store(cr.ds_full ~ '.H') }}
    DEC LR6 1 ;;
    BLT.S CR0 LR6 zero_row ;;
padded:
    BLT.S CR0 LR14 group ;;
    {% if out0_d3 // 128 %}INC LR2 {{ out0_d3 // 128 }} ;;{% endif %}
    {% if out0_d3 % 128 %}INC LR3 {{ out0_d3 % 128 }} ;;{% endif %}
    SET LR8 CR0 ;;
    INC LR8 128 ;;
    BLT.S LR3 LR8 head_advanced ;;
    DEC LR3 128 ; INC LR2 1 ;;
head_advanced:
    {{ literal('LR8', out0_d1*out0_d3//128) }}
    SUB LR6 LR2 LR1 ;;
    BLT.S LR6 LR8 head ;;
    {% if (out0_d1*out0_d3) % 128 %}
    SET LR8 CR0 ;;
    INC LR8 {{ (out0_d1*out0_d3) % 128 }} ;;
    BLT.S LR3 LR8 head ;;
    {% endif %}
    {{ literal('LR8', (in0_d2+127)//128) }}
    ADD LR1 LR1 LR8 ;;
    BLT.S LR1 {{ cr.token_stride }} batch ;;
    HALT ;;
