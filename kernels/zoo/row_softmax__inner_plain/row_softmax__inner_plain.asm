{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set work = cr.scratch_qf ~ '.H' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{# Unroll only short chunk scans; the outer row traversal stays dynamic. #}
{% set chunks = (n + 127) // 128 %}
{% set short = chunks <= 12 %}
{% set batch = 192 if chunks > 2 else 128 %}
{% set phases = 1 %}
{% macro lut(table) %}
    SUB LR6 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR6 ; INC LR6 1 ;;
{% endfor %}
{% endmacro %}
{% macro imm(reg,val) %}
    SET {{ reg }} CR0 ;;
    INC {{ reg }} {{ val }} ;;
{% endmacro %}
{% macro clear(extra='') %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST {{ extra }} ;;
{% endmacro %}
{# Generate the dyadic coefficients for log2(e)/2 and a root scale. #}
{% macro coefficient(power,count,slot) %}
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
{{ clear() }}
{{ imm('LR6',power) }}
power_{{ slot }}:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; DEC LR6 1 ; BLT.S CR1 LR6 power_{{ slot }} ;;
{{ imm('LR1',slot) }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
{{ clear() }}
{{ imm('LR6',count) }}
count_{{ slot }}:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; DEC LR6 1 ; BLT.S CR1 LR6 count_{{ slot }} ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ;;
{{ lut(cr.lut_exp2) }}
{{ imm('LR10',128) }}
    ADD LR11 LR10 LR10 ;;
    ADD LR13 LR11 LR10 ; SET LR12 CR0 ;;
{{ imm('LR9',7) }}
{{ clear() }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR9 ;;
{{ coefficient(2,3,5) }}
{{ coefficient(13,21,6) }}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR13 ;;
{{ coefficient(5,1,8) }}
{{ coefficient(10,1,10) }}
    SET LR8 {{ cr.K }} ;;
    DEC LR8 1 ;;
    SUB LR7 LR8 CR1 ;;

{% macro scan(label) %}
{% if short and label == 'exp' %}
    SET LR4 LR2 ; SET LR3 LR14 ; LD.MULT R1 LR1 {{ cr.tmp }} ;;
{% elif short %}
{% for i in range(chunks) %}
{{ caller(tail if loop.last else full, loop.last, loop.first) }}
{% endfor %}
{% endif %}
{% if short and label == 'exp' %}
{% for i in range(chunks) %}
{{ caller(tail if loop.last else full, loop.last, loop.first) }}
{% endfor %}
{% else %}
{% if not short %}
    SET LR4 LR2 ; SET LR3 CR0 ;;
    BEQ LR8 CR0 {{ label }}_tail ;;
{{ label }}_full:
{{ caller(full, false, true) }}
{{ label }}_tail:
{{ caller(tail, true, true) }}
{% endif %}
{% endif %}
{% endmacro %}
{% macro next_chunk(label,last) %}{% if not last %} ; INC LR3 1{% if not short %} ; BLT.S LR3 LR7 {{ label }}_full{% endif %}{% endif %}{% endmacro %}
{% macro maximum(ds,first) %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{% if first %}.FIRST{% endif %} LR0 {{ ds }} ; INC LR4 1 ;;
{% endmacro %}

{# Short rows share LUT loads across a tile. LR14 addresses its root pairs,
   LR8/LR7 delimit the tile in input/output row coordinates. #}
{% if short %}
    SET LR9 CR0 ; SET LR15 CR0 ;;
{% for i in range((out0_d2 * chunks + 254) // 255) %}    INC LR9 {{ [255, out0_d2 * chunks - i * 255] | min }} ;;
{% endfor %}
tile:
    BEQ LR2 LR9 plane_advance ;;
    B tile_ready ;;
plane_advance:
    SET LR15 LR9 ;;
{% for i in range((out0_d2 * chunks + 254) // 255) %}    INC LR9 {{ [255, out0_d2 * chunks - i * 255] | min }} ;;
{% endfor %}    SET LR0 CR0 ;;
    B tile_ready ;;
{% if false %}
{% set plane_k_t = out0_d2 * chunks %}
{% set step_d1 = plane_k_t * out0_d0 %}
{% set wrap_coeff = (out0_d1 - 1) * out0_d0 - 1 %}
{% set wrap_sub = wrap_coeff * plane_k_t %}
    SET LR1 CR0 ;;
{% if step_d1 <= 255 %}    INC LR1 {{ step_d1 }} ;;
{% else %}    SET LR0 CR0 ;;
    INC LR0 {{ out0_d0 }} ;;
plane_step_loop:
    ADD LR1 LR1 {{ cr.plane_k }} ; DEC LR0 1 ; BNE LR0 CR0 plane_step_loop ;;
{% endif %}
    SET LR8 CR0 ; SET LR0 LR15 ;;
plane_d1_loop:
    BLT.S LR0 LR1 plane_d1_done ;;
    SUB LR0 LR0 LR1 ; INC LR8 1 ; B plane_d1_loop ;;
plane_d1_done:
{% if out0_d1 <= 1 %}
    ADD LR15 LR15 {{ cr.plane_k }} ; B plane_done ;;
{% else %}
    SET LR0 CR0 ;;
    INC LR0 {{ out0_d1 - 1 }} ;;
    BEQ LR8 LR0 plane_wrap ;;
    ADD LR15 LR15 LR1 ; B plane_done ;;
plane_wrap:
{% if wrap_sub == 0 %}    NOP ;;
{% elif wrap_sub <= 255 %}    SET LR0 CR0 ;;
    INC LR0 {{ wrap_sub }} ;;
    SUB LR15 LR15 LR0 ;;
{% else %}    SET LR0 CR0 ; SET LR8 CR0 ;;
{% for i in range((wrap_coeff + 254) // 255) %}    INC LR8 {{ 255 if wrap_coeff - i * 255 > 255 else wrap_coeff - i * 255 }} ;;
{% endfor %}plane_wrap_loop:
    ADD LR0 LR0 {{ cr.plane_k }} ; DEC LR8 1 ; BNE LR8 CR0 plane_wrap_loop ;;
    SUB LR15 LR15 LR0 ;;
{% endif %}
{% endif %}
plane_done:
    ADD LR9 LR9 {{ cr.plane_k }} ; SET LR0 CR0 ;;
{% endif %}
tile_ready:
    SET LR8 LR2 ; SET LR7 LR2 ; SET LR14 CR0 ;;
{% set parts = (batch * chunks + 254) // 255 %}
{% for i in range(parts) %}    INC LR7 {{ (batch * chunks) // parts + (1 if i < (batch * chunks) % parts else 0) }} ;;
{% endfor %}
    BLT.S LR7 LR9 tile_nocap ;;
    SET LR7 LR9 ;;
tile_nocap:
    BLT.S LR7 {{ cr.M }} tile_limit ;;
    SET LR7 {{ cr.M }} ;;
tile_limit:
{% else %}
row:
{% endif %}
{{ lut(cr.lut_exp2) }}
{% if short %}
    SET LR6 CR0 ; SET LR1 CR1 ; SUB LR5 LR7 {{ cr.K }} ;;
    INC LR6 5 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    INC LR6 3 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR11 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% endif %}
{% if short %}
exp_row:
{% endif %}
{% if not short %}
    SET LR6 CR0 ; SET LR1 CR1 ; SET LR4 LR2 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR6 5 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
{% endif %}
{% if not short %}    INC LR6 3 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR11 ;;{% endif %}
{% if short %}
{% if n <= 128 %}    SET LR4 LR2 ;;{% endif %}
{% for i in range(chunks) %}
{% set ds = tail if loop.last else full %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }}{% if not loop.last %}{% if loop.first and n > 128 %} ; ADD LR4 LR2 CR1{% else %} ; INC LR4 1{% endif %} ; LD.MULT R0 LR4 {{ cr.in0 }}{% else %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% if chunks > 1 %} ; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %}{% endif %} ;;
{% endfor %}
{% else %}
    BEQ LR8 CR0 max_single ;;
{{ maximum(full,true) }}
    SET LR3 CR1 ;;
    BEQ LR3 LR8 max_tail ;;
max_full:
{{ maximum(full,false) }}
    INC LR3 1 ;;
    BLT.S LR3 LR8 max_full ;;
max_tail:
{{ maximum(tail,false) }}
    B max_ready ;;
max_single:
{{ maximum(tail,true) }}
max_ready:
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
{% endif %}
{% if not short %}    LD.MULT R1 LR1 {{ cr.tmp }} ;;{% endif %}

{% call(ds,last,first) scan('exp') %}
{% if not short and (first or phases == 1) %}
    LD.MULT R0 LR4 {{ cr.in0 }}{% if short and not first and phases == 1 %} ; INC LR3 1{% endif %} ;;
{% endif %}
{% for coeff in ['LR0','LR11','LR13'] %}
    MULT.RC.VV {{ coeff }} R0 0 LR0 {{ ds }} {{ q }} ; ACC.{{ 'SUB' if coeff == 'LR11' else 'ADD' }}{% if loop.first %}.FIRST{% endif %}{% if short and not first and loop.first %} ; INC LR3 1{% endif %} ;;
    MULT.RC.VE {{ coeff }} LR10 0 LR0 {{ ds }} {{ q }} ; ACC.{{ 'ADD' if coeff == 'LR11' else 'SUB' }}{% if loop.last %} ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3{% if short and last %} ; ADD LR2 LR2 {{ cr.K }} ; INC LR14 {{ 2 * chunks }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR2 LR5 exp_row{% else %}{% if not short %} ; ADD LR5 LR3 {{ cr.K }}{% endif %} ; INC LR4 1{% if short and not last %} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}{% endif %}{% endif %} ;;
{% endfor %}
{% if phases == 1 and not last and not short %}    INC LR3 1 ; BLT.S LR3 LR7 exp_full ;;
{% endif %}
{% for phase in range(phases - 1) %}
    MULT.RC.VE LR11 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR5{% if not loop.first %} ; ADD LR5 LR5 {{ cr.K }}{% endif %}{% if loop.last %}{% if not short %}{{ next_chunk('exp',last) }}{% endif %}{% if short and not last %} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}{% endif %} ;;
{% endfor %}
{% endcall %}

{% if short %}
    SET LR2 LR8 ; SET LR14 CR0 ;;
    ADD LR8 LR15 LR2 ;;
    SUB LR8 LR8 LR9 ;;
{% for i in range((out0_d2 * chunks + 254) // 255) %}    INC LR8 {{ [255, out0_d2 * chunks - i * 255] | min }} ;;
{% endfor %}
{{ lut(cr.lut_reciprocal) }}
normalize_row:
{% endif %}

{# Average root quantization error by sampling scales across one octave. #}
{% macro weights(ds,reduce=false,last=false,first=false) %}
{% if not short %}    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR12 ; ADD LR5 LR3 {{ cr.K }} ;;
{% endif %}
{% for phase in range(phases) %}
    MULT.RC.VS LR12 0 LR0 {{ ds }} {{ root }} ; {% if reduce %}AGG.SUM LR0 {{ ds }}{% else %}ACC.ADD{% if loop.first %}.FIRST{% endif %}{% endif %}{% if not loop.last %} ; LD.MULT.CYCLIC LR5 {{ cr.roots }} LR12{% if not loop.first %} ; ADD LR5 LR5 {{ cr.K }}{% endif %}{% elif reduce %}{% if last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR0{% else %}{% if short %} ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR12{% else %}{{ next_chunk('sum',last) }}{% endif %}{% endif %}{% else %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR6{% if short and first %} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR11 ; INC LR6 11{% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}
{{ clear('; SET LR4 LR8 ; SET LR3 LR14 ; SET LR1 CR1 ; LD.MULT.CYCLIC LR14 ' ~ cr.roots ~ ' LR12' if short else '') }}
{% call(ds,last,first) scan('sum') %}
{{ weights(ds,true,last,first) }}
{% endcall %}

{# Split the sum and refine the reciprocal using its rounding residual. #}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ work }} ; ACC.SUB ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ work }} ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.tmp }} ;;
{% if not short %}{{ lut(cr.lut_reciprocal) }}{% endif %}
{% if short %}    SET LR5 LR9 ;;
    SET LR9 CR0 ;;
    INC LR9 7 ;;
{% endif %}    MULT.EE LR10 CR1 0 LR0 {{ full }} {{ work }} ; ACC.ADD ; ACTIVATE.QUANTIZE reciprocal {{ full }} {{ work }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR12 ;;
    MULT.RC.VE LR12 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; SET LR6 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR10{% if short %} ; SET LR9 LR5{% endif %} ;;
    INC LR6 10 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR12 ;;
    MULT.RC.VE LR12 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR10 LR0 0 LR0 {{ full }} {{ work }} ; ACC.SUB ;;
    MULT.RC.VE LR10 LR10 0 LR0 {{ full }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR12 ;;
    MULT.RC.VS LR12 0 LR0 {{ full }} {{ work }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ work }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR1 ; SET LR6 CR0{% if short %} ; SET LR4 LR8 ; SET LR3 LR14 ; LD.MULT.CYCLIC LR14 {{ cr.roots }} LR12{% endif %} ;;
{% if not short %}    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR11 ; INC LR6 11 ;;{% endif %}

{% call(ds,last,first) scan('normalize') %}
{{ weights(ds,first=first) }}
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR6 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ; LD.MULT R1 LR6 {{ cr.tmp }} ;;
    MULT.RC.VV LR10 R1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD{% if short and last %} ; ADD LR2 LR2 {{ cr.K }} ; ADD LR8 LR8 {{ cr.K }}{% endif %} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.RC.VV LR11 R1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD{% if act == 'identity' %} ; ACTIVATE.QUANTIZE relu {{ ds }} {{ qo }} {{ cr.unpacked }} LR5 ; SET LR5 LR4 ; INC LR4 1{{ next_chunk('normalize',last) }}{% if short and not last %} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR12{% elif short %} ; INC LR14 {{ 2 * chunks }} ; BLT.S LR2 LR7 normalize_row{% endif %}{% endif %} ;;
{% if act != 'identity' %}    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ work }} ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.unpacked }} LR5 ; SET LR5 LR4 ; INC LR4 1{{ next_chunk('normalize',last) }}{% if short and not last %} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR12{% elif short %} ; INC LR14 {{ 2 * chunks }} ; BLT.S LR2 LR7 normalize_row{% endif %} ;;{% endif %}
{% endcall %}
{% if short %}
    BLT.S LR2 {{ cr.M }} tile ;;
{% else %}
    ADD LR2 LR2 {{ cr.K }} ;;
    BLT.S LR2 {{ cr.M }} row ;;
{% endif %}
{# Scatter each unpacked row into its packed destination. #}
{% macro packgroup(tag, count) %}
{% for block in range((2 * n + 127) // 128) %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
{% for slot in range(count) %}
{% set begin = [slot * n, block * 128] | max %}
{% set end = [(slot + 1) * n, (block + 1) * 128] | min %}
{% if end > begin %}
{% set srcbegin = begin - slot * n %}
{% set srcend = end - slot * n %}
{% for chunk in range(srcbegin // 128, (srcend + 127) // 128) %}
{% set a = [srcbegin, chunk * 128] | max %}
{% set b = [srcend, (chunk + 1) * 128] | min %}
    SET LR12 LR1 ;;
{% if slot * chunks + chunk %}    INC LR12 {{ slot * chunks + chunk }} ;;
{% endif %}    LD.MULT R0 LR12 {{ cr.unpacked }} ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ;;
{% if a % 128 %}    INC LR7 {{ a % 128 }} ;;
{% endif %}{% if (slot * n + a) % 128 %}    INC LR9 {{ (slot * n + a) % 128 }} ;;
{% endif %}{% for i in range(24) %}    ADD LR7 LR7 LR7 ; ADD LR9 LR9 LR9 ;;
{% endfor %}    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD6 LRD8 7 ;;
{% if b - a > 1 %}    SET LR5 CR0 ;;
    INC LR5 {{ b - a - 1 }} ;;
pack_{{ tag }}_{{ block }}_{{ slot }}_{{ chunk }}:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD6 LRD8 7 ; ADDBI LRD6 1 ; ADDBI LRD8 1 ; DEC LR5 1 ; BNE LR5 CR0 pack_{{ tag }}_{{ block }}_{{ slot }}_{{ chunk }} ;;
{% endif %}
{% endfor %}{% endif %}{% endfor %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qo }} {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; DEC LR2 1 ;;
pack_plane:
    SET LR3 CR0 ;;
{% if out0_d2 // 2 > 0 %}
pack_pair:
{{ packgroup('pair', 2) }}
{% for i in range((2 * chunks + 254) // 255) %}    INC LR1 {{ [255, 2 * chunks - i * 255] | min }} ;;
{% endfor %}    INC LR3 1 ;;
    SET LR10 CR0 ;;
    INC LR10 {{ out0_d2 // 2 }} ;;
    BLT.S LR3 LR10 pack_pair ;;
{% endif %}
{% if out0_d2 % 2 %}{{ packgroup('odd', 1) }}
{% for i in range((chunks + 254) // 255) %}    INC LR1 {{ [255, chunks - i * 255] | min }} ;;
{% endfor %}{% endif %}
    INC LR4 1 ; SET LR10 CR0 ;;
{% for i in range((out0_d0 * out0_d1 + 254) // 255) %}    INC LR10 {{ [255, out0_d0 * out0_d1 - i * 255] | min }} ;;
{% endfor %}    BLT.S LR4 LR10 pack_plane ;;
    HALT ;;
