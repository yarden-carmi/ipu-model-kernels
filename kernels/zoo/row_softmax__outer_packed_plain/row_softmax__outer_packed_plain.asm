{# Read each handed lane-3 row in place. #}
{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set chunks = (n+127)//128 %}
{% set ipack = 1 %}
{% set opack = 1 %}
{% set outer = false %}
{% set source = cr.gathered %}
{% set act = act_out0 | default('identity') %}
{% macro lut(table, clear3=false, prime=false) %}
    DEC LR5 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR5 ; INC LR5 1{% if clear3 and loop.last %} ; SET LR3 CR0{% endif %} ;;
{% endfor %}
    SET LR5 CR0{% if prime %} ; LD.MULT.CYCLIC LR0 {{ cr.roots }} LR6{% endif %} ;;
{% endmacro %}
{% macro power(delta,slot) %}
{% for i in range(delta) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} {{ slot }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro coefficient(base,unit,count) %}
    LD.MULT R0 {{ base }} {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 {{ unit }} {{ cr.tmp }} ;;
{% for i in range(count) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} {{ unit }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro num(reg,v) %}
{% if false %}
    SET {{ reg }} {{ cr.tail }}.H ;;
{% elif false %}
    SET {{ reg }} {{ cr.tail }}.H ;; INC {{ reg }} 1 ;;
{% else %}
    SET {{ reg }} CR0 ;;
{% if v <= 1024 %}
{% for i in range(v // 128) %}    INC {{ reg }} 128 ;;
{% endfor %}{% if v % 128 %}    INC {{ reg }} {{ v % 128 }} ;;
{% endif %}
{% else %}
{% for s in [28,21,14,7,0] %}
{% if v//(2**(s+7)) %}{% for bit in range(7) %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}{% endif %}
{% if (v//(2**s))%128 %}    INC {{ reg }} {{ (v//(2**s))%128 }} ;;
{% endif %}{% endfor %}
{% endif %}
{% endif %}
{% endmacro %}
{# Gather the lane-2 input into logical lane-3 rows. #}
{% macro gather_outer(count, label) %}
    SET LR1 CR0 ;;
{{ num('LR9',count) }}
gather_outer_lane_{{ label }}:
    SET LR13 LR2 ;;
{% for c in range(chunks) %}
    SET LR8 CR0 ; LD.MULT R0 LR13 {{ cr.in0 }} ;;
    DEC LR8 1 ;;
{{ num('LR10', [128, n-c*128] | min - 1) }}
{% if [128, n-c*128] | min > 1 %}
    DEC LR10 1 ;;
    DEC LR10 1 ;;
gather_outer_element_{{ label }}_{{ c }}:
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ one }} ; LD.MULT R0 LR13 {{ cr.in0 }} ; ADD LR13 LR13 LR11 ; INC LR8 1 ; BLT.S LR8 LR10 gather_outer_element_{{ label }}_{{ c }} ;;
{% endif %}
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ one }} ; ACTIVATE.QUANTIZE identity {{ tail if loop.last else full }} {{ q }} {{ cr.staged }} LR3 ; INC LR3 1 ; INC LR8 1 ;;
{% if in0_d2 > 1 %}
    LD.MULT R0 LR3 {{ cr.staged }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ tail if loop.last else full }} {{ q }} {{ cr.staged }} LR4 ; INC LR4 1 ;;
{% endif %}
{% if not loop.last %}    ADD LR13 LR13 LR11 ;;{% endif %}
{% endfor %}
    INC LR1 1 ; DEC LR9 1 ; BNE LR9 CR1 gather_outer_lane_{{ label }} ;;
{% endmacro %}
{% if in0_d0 == 1 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ; DEC LR2 1 ;;
{{ num('LR14', rows) }}
gather_input_row:
{% for c in range(chunks) %}
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
{% for part in range(2) %}
{% set size = [64, [n - c * 128 - part * 64, 0] | max] | min %}
{% if size > 0 %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR1 CR0 ; INC LR2 1 ;;
    DEC LR1 1 ;;
{{ num('LR9', size) }}
gather_input_{{c}}_{{part}}:
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ one }} ; INC LR8 1 ; INC LR1 1 ; DEC LR9 1 ; BNE LR9 CR1 gather_input_{{c}}_{{part}} ;;
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ tail if loop.last else full }} {{ q }} {{ cr.gathered }} LR3 ; INC LR3 1 ;;
{% endfor %}
    DEC LR14 1 ; BNE LR14 CR1 gather_input_row ;;
{% elif n <= 128 // in0_d0 and in0_d0 <= 128 %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR12 CR0 ;;
    DEC LR3 1 ;;
{{ num('LR11', in0_d0) }}
gather_batch_lanes:
    SET LR2 CR0 ;;
{{ num('LR14', in0_d1 * in0_d2) }}
gather_row_lanes:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR8 CR0 ; SUB LR1 LR12 LR11 ;;
    DEC LR8 1 ;;
{{ num('LR9', n) }}
gather_element_lanes:
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ one }} ; INC LR8 1 ; ADD LR1 LR1 LR11 ; DEC LR9 1 ; BNE LR9 CR1 gather_element_lanes ;;
    ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.gathered }} LR3 ; INC LR3 1 ;;
{{ num('LR13', ((in0_d3 + 63) // 64) * ((in0_d0 * 64 + 127) // 128)) }}
    ADD LR2 LR2 LR13 ; DEC LR14 1 ; BNE LR14 CR1 gather_row_lanes ;;
{{ num('LR13', in0_d0 - 1) }}
    INC LR12 1 ; BLT.S LR12 LR13 gather_batch_lanes ;;
{% endif %}
{% if false %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% if in0_d2 > 1 %}{{ num('LR4', 2 * rows * chunks - 1) }}{% endif %}
{{ num('LR11', (in0_d2+127)//128) }}
{{ num('LR6', in0_d0 * in0_d1) }}
gather_outer_plane:
{% if in0_d2 // 128 %}
{{ num('LR14', in0_d2 // 128) }}
gather_outer_group:
{{ gather_outer(128, 'full') }}
    INC LR2 1 ; DEC LR14 1 ; BNE LR14 CR1 gather_outer_group ;;
{% endif %}
{% if in0_d2 % 128 %}
{{ gather_outer(in0_d2 % 128, 'tail') }}
    INC LR2 1 ;;
{% endif %}
{{ num('LR10', (in0_d3 - 1) * ((in0_d2+127)//128)) }}
    ADD LR2 LR2 LR10 ; DEC LR6 1 ; BNE LR6 CR1 gather_outer_plane ;;
{% endif %}
{# Read packed groups in place, extracting each logical row. #}
{% macro gather_lanes(count, label) %}
{% if n == 64 and in0_d3 == 64 %}
    SET LR13 LR2 ;;
{% if count >= 2 %}
{{ num('LR11', count // 2) }}
gather_pairs_{{label}}:
    LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR0 ;;
    SET LR1 CR0 ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.staged }} LR3 ; INC LR3 1 ;;
    INC LR1 64 ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.staged }} LR3 ; INC LR3 1 ; INC LR13 1 ; DEC LR11 1 ; BNE LR11 CR1 gather_pairs_{{label}} ;;
{% endif %}
{% if count % 2 %}
    LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR0 ;;
    SET LR1 CR0 ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.staged }} LR3 ; INC LR3 1 ;;
{% endif %}
{% else %}
{% for slot in range(count) %}
{% for c in range(chunks) %}
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
{% set off = slot * in0_d3 + c * 128 %}
{% set length = [128, n-c*128] | min %}
{% set first = [length, 128 - off % 128] | min %}
{% if off % 128 % 16 == 0 and first == length %}
    SET LR13 LR2 ;;
{{ num('LR9', off // 128) }}
    ADD LR13 LR13 LR9 ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR0 ;;
{{ num('LR1', off % 128) }}
    MULT.RC.VE LR1 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ tail if loop.last else full }} {{ q }} {{ cr.staged }} LR3 ; INC LR3 1 ;;
{% else %}
{% for part in range(2) %}
{% set size = first if part == 0 else length-first %}
{% if size %}
    SET LR13 LR2 ;;
{{ num('LR9', off // 128 + part) }}
    ADD LR13 LR13 LR9 ; LD.MULT R0 LR13 {{ cr.in0 }} ;;
{{ num('LR1', off % 128 if part == 0 else 0) }}
    DEC LR1 1 ;;
{% if size <= 32 %}
{% for i in range(size) %}
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ one }} ; INC LR8 1 ; INC LR1 1 ;;
{% endfor %}
{% else %}
{{ num('LR9', size-1) }}
gather_{{label}}_{{slot}}_{{c}}_{{part}}:
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ one }} ; INC LR8 1 ; INC LR1 1 ; DEC LR9 1 ; BNE LR9 CR0 gather_{{label}}_{{slot}}_{{c}}_{{part}} ;;
{% endif %}
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ tail if loop.last else full }} {{ q }} {{ cr.staged }} LR3 ; INC LR3 1 ;;
{% endif %}
{% endfor %}
{% endfor %}
{% endif %}
{% endmacro %}
{% if false %}
{# Transpose the producer's packed height-lane layout into logical rows. #}
{% set pack = [4, [1, 128 // in0_d2] | max] | min %}
{% set hchunks = (in0_d2 * pack + 127) // 128 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{{ num('LR6', in0_d0 * in0_d1) }}
input_plane:
{{ num('LR14', in0_d2) }}
    SET LR1 CR0 ;;
input_height:
{% for slot in range(1, pack) %}
{{ num('LR' ~ ([4, 5, 7][slot - 1]), slot * in0_d2) }}
    ADD LR{{ [4, 5, 7][slot - 1] }} LR{{ [4, 5, 7][slot - 1] }} LR1 ;;
{% endfor %}
{% for c in range(chunks) %}
    SET LR8 CR0 ; SET LR13 LR2 ;;
    DEC LR8 1 ;;
{% if c %}{{ num('LR9', c * 128 // pack * hchunks) }}    ADD LR13 LR13 LR9 ;;{% endif %}
{{ num('LR10', [128, n-c*128] | min) }}
input_columns_{{c}}:
    LD.MULT R0 LR13 {{ cr.in0 }} ;;
{% for slot in range(pack) %}
    MULT.EE {{ 'LR1' if slot == 0 else 'LR' ~ ([4, 5, 7][slot - 1]) }} CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ one }} ; INC LR8 1 ; DEC LR10 1 ;;
{% if not loop.last %}    BEQ LR10 CR0 input_chunk_done_{{c}} ;;{% endif %}
{% endfor %}
{{ num('LR9', hchunks) }}
    ADD LR13 LR13 LR9 ; BNE LR10 CR0 input_columns_{{c}} ;;
input_chunk_done_{{c}}:
    ACTIVATE.QUANTIZE identity {{ tail if loop.last else full }} {{ q }} {{ cr.staged }} LR3 ; INC LR3 1 ;;
{% endfor %}
    INC LR1 1 ; DEC LR14 1 ; BNE LR14 CR1 input_height ;;
{{ num('LR9', ((in0_d3 + pack - 1) // pack) * hchunks) }}
    ADD LR2 LR2 LR9 ; DEC LR6 1 ; BNE LR6 CR1 input_plane ;;
{% endif %}
{% if false %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{{ num('LR6', in0_d0) }}
outer_batch:
{{ num('LR14', in0_d2 // ipack) }}
outer_group:
    SET LR1 CR0 ;;
{{ num('LR10', ipack * in0_d3 - 1) }}
outer_pixel:
    SET LR8 CR0 ; SET LR13 LR2 ;;
    DEC LR8 1 ;;
{{ num('LR9', n - 1) }}
    LD.MULT R0 LR13 {{ cr.in0 }} ;;
{{ num('LR11', (in0_d2 // ipack) * ((ipack * in0_d3 + 127)//128)) }}
{# The outer-axis gather is needed only when the reduction axis is not the handed lane-3 axis. #}
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ one }} ; ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.staged }} LR3 ; INC LR3 1 ; INC LR8 1 ;;
    INC LR1 1 ; BLT.S LR1 LR10 outer_pixel ;;
    INC LR2 1 ; DEC LR14 1 ; BNE LR14 CR1 outer_group ;;
{{ num('LR9', (in0_d1-1) * (in0_d2 // ipack)) }}
    ADD LR2 LR2 LR9 ; DEC LR6 1 ; BNE LR6 CR1 outer_batch ;;
{% elif ipack != 1 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
{% if n == 64 %}{{ num('LR3', (2 * rows + 4) * chunks) }}{% endif %}
    DEC LR3 1 ;;
{{ num('LR6', in0_d0) }}
gather_batch:
{{ num('LR12', in0_d1) }}
gather_channel:
{% if in0_d2 // ipack %}
{{ num('LR14', in0_d2 // ipack) }}
gather_group:
{{ gather_lanes(ipack, 'full') }}
{{ num('LR10', ((ipack * in0_d3 + 2047)//2048)*16) }}
    ADD LR2 LR2 LR10 ; DEC LR14 1 ; BNE LR14 CR1 gather_group ;;
{% endif %}
{% if in0_d2 % ipack %}
{{ gather_lanes(in0_d2 % ipack, 'tail') }}
{{ num('LR10', ((ipack * in0_d3 + 2047)//2048)*16) }}
    ADD LR2 LR2 LR10 ;;
{% endif %}
    DEC LR12 1 ; BNE LR12 CR1 gather_channel ;;
    DEC LR6 1 ; BNE LR6 CR1 gather_batch ;;
{% endif %}
    SET LR2 CR0 ; SET LR3 CR0 ;;
{# First and tail chunks get their own masks; only the interior can loop. #}
{% macro scan(tag) %}
{% if chunks <= 2 %}
{% for i in range(chunks) %}{{ caller(tail if loop.last else full, loop.first, loop.last, '') }}{% endfor %}
{% else %}
{{ caller(full, true, false, '') }}
{{ num('LR10',chunks-2) }}
{{ tag }}_middle:
{{ caller(full, false, false, ' ; DEC LR10 1 ; BNE LR10 CR1 ' ~ tag ~ '_middle') }}
{{ caller(tail, false, true, '') }}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR14 CR0 ; SET LR7 CR1 ; INC LR6 5 ;;
    INC LR14 6 ;;
{{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    SET LR9 CR0 ;;
    INC LR9 7 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
{{ power(1,'LR7') }}
{{ power(4,'LR6') }}
{{ power(4,'LR0') }}
{{ power(4,'LR14') }}
{{ coefficient('LR7','LR6',7) }}
{{ coefficient('LR0','LR14',4) }}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; SET LR13 CR0 ;;
    INC LR13 128 ; LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR13 ; SET LR2 CR0 ;;
{% if false %}{{ num('LR14', 384) }}{% endif %}
    SET LR6 CR0 ;;
    INC LR6 128 ;;
    INC LR6 128 ; SET LR1 CR1 ;;
    SET LR11 LR6 ;;
    SET LR7 CR0 ; DEC LR2 1 ;;
    DEC LR7 1 ;;
{% if opack > 1 %}
{{ num('LR7', rows * chunks - 1) }}
{% endif %}
    SET LR12 CR0 ;;
    INC LR12 5 ;;
{{ num('LR15', chunks) }}
{% if chunks == 1 %}
    SET LR4 LR2 ;;
{{ num('LR10', rows * chunks) }}
{% if n == 64 %}{{ num('LR14', (2 * rows + 4) * chunks) }}{% endif %}
{% endif %}
row:
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
{{ num('LR8', chunks - 1) }}
{% if chunks == 1 %}
{% if n == 64 %}
    INC LR4 1 ; DEC LR5 1 ;;
    ADD LR9 LR4 LR14 ; LD.MULT.CYCLIC LR9 {{ source }} LR6 ;;
{% else %}
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ source }} LR6 ; DEC LR5 1 ;;
{% endif %}
{% else %}
    ADD LR4 LR2 CR1 ; LD.MULT.CYCLIC LR4 {{ source }} LR6 ;;
{% endif %}
{% call(ds,first,last,step) scan('max') %}
    MULT.RC.VE LR11 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{% if first %}.FIRST{% endif %} LR0 {{ ds }}{% if last %} ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR1{% if chunks == 1 %} ; LD.MULT R0 LR12 {{ cr.tmp }}{% endif %}{% else %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ source }} LR6{% endif %}{{ step }} ;;
{% endcall %}
{% if chunks > 1 %}
{{ lut(cr.lut_exp2) }}
    LD.MULT R1 LR1 {{ cr.tmp }} ; SET LR4 LR2 ; SET LR3 CR0 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ source }} LR6 ; DEC LR3 1 ;;
    LD.MULT R0 LR12 {{ cr.tmp }} ;;
{% else %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
{% endif %}
{% call(ds,first,last,step) scan('exp') %}
{% if chunks > 1 and not first %}
    LD.MULT R0 LR12 {{ cr.tmp }} ;;
{% endif %}
{% if false %}
    ADD LR9 LR15 LR15 ;;
    INC LR9 2 ;;
    ADD LR9 LR9 LR4 ; LD.MULT.CYCLIC LR9 {{ cr.staged }} LR14 ;;
{% endif %}
    MULT.RC.VV LR11 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; INC LR12 1 ; LD.MULT R0 LR12 {{ cr.tmp }} ;;
{% if false %}
    MULT.RC.VV LR14 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; INC LR12 1 ; LD.MULT R0 LR12 {{ cr.tmp }} ;;
{% endif %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; DEC LR12 1 {% if chunks == 1 %}; LD.LUT 1 {{ cr.lut_exp2 }} LR5 ; INC LR5 1{% endif %} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD {% if chunks == 1 %}; LD.LUT 2 {{ cr.lut_exp2 }} LR5 ; INC LR5 1{% endif %} ;;
{% if false %}    MULT.RC.VV LR14 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;{% endif %}
{% if chunks == 1 %}
    LD.LUT 3 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ; SET LR3 CR0 ;;
{% endif %}
    MULT.RC.VE LR13 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3 {% if chunks > 1 %}; INC LR3 1{% else %}; SET LR5 CR0{% endif %} ; SET LR9 CR0 ;;
    INC LR9 7 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
    ADD LR9 LR15 LR3 ; MULT.VE LR0 {{ 'CR0' if n % 128 == 0 else cr.tiny }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR9{% if not last %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ source }} LR6{% endif %}{% if not step %} ;;
{% else %} ;;
    DEC LR10 1 ; BNE LR10 CR1 exp_middle ;;
{% endif %}
{% endcall %}
{{ lut(cr.lut_reciprocal, true, true) }}
{{ num('LR9', chunks-1) }}
{% call(ds,first,last,step) scan('sum') %}
    LD.MULT R0 LR9 {{ cr.roots }} ; INC LR9 1 ;;
    MULT.RC.VV LR6 R0 0 LR0 {{ ds }} {{ root }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }}{% if last %} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.tmp }} LR0{% else %} ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR6{% endif %}{{ step }} ;;
{% endcall %}
    {% if chunks > 1 %}SET LR3 CR0 ; {% endif %}LD.MULT R1 LR0 {{ cr.tmp }} ;;
{% if chunks > 1 %}    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR6 ;;
{% endif %}
{{ num('LR9', chunks-1) }}
{% call(ds,first,last,step) scan('norm') %}
    MULT.RC.VE LR6 LR13 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ root }} {{ cr.tmp }} LR0 ; LD.MULT R0 LR9 {{ cr.roots }} ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR6 ;;
    MULT.RC.VV LR6 R0 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.scratch_qf }}.H {{ cr.staged }} LR7 ; INC LR7 1 ;;
    LD.MULT R0 LR7 {{ cr.staged }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.tiny }} 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.tail }}.H {{ cr.staged }} LR8 ; INC LR8 1{% if not last %} ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR6{% endif %}{{ step }} ;;
{% endcall %}
    SET LR2 LR4 ; SET LR3 CR0 ; SET LR1 CR0 ;;
    INC LR1 128 ;;
{{ num('LR9', chunks) }}
    SET LR8 LR9 ;;
    SUB LR4 LR2 LR9 ;;
{{ num('LR9', 2 * chunks) }}
    ADD LR4 LR4 LR9 ;;
{% if chunks > 1 %}{{ num('LR10', 7) }}{% endif %}
{% if chunks > 1 %}{{ num('LR12', chunks) }}{% endif %}
{% macro output_chunk(ds) %}
    LD.MULT R0 LR3 {{ cr.staged }} ; INC LR4 1 ;;
    LD.MULT R1 LR8 {{ cr.staged }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.scratch_qf }}.H {{ cr.staged }} LR4 ; INC LR3 1 ;;
{% if chunks > 1 %}{{ num('LR10', rows * chunks) }}{% endif %}
    ADD LR9 LR10 LR4 ; MULT.VE LR1 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.tail }}.H {{ cr.staged }} LR9 ; INC LR8 1 ;;
{% endmacro %}
{% if chunks > 1 and chunks <= 2 %}
{% for i in range(chunks - 1) %}
{{ output_chunk(full) }}
{% endfor %}
{% elif chunks > 1 %}
    DEC LR12 1 ;;
row_output:
{{ output_chunk(full) }}
    DEC LR12 1 ; BNE LR12 CR1 row_output ;;
{% endif %}
{{ output_chunk(tail) }}
{{ num('LR9', 2 * chunks) }}
    SUB LR4 LR4 LR9 ;;
{{ num('LR9', rows * chunks - 1) }}
    SET LR1 CR1 ; SET LR12 CR0 ;;
    INC LR12 5 ; BLT.S LR2 LR9 row ;;
{% if n == 64 %}
    SET LR7 CR0 ; SET LR10 CR0 ;;
    DEC LR7 1 ; INC LR10 7 ; SET LR0 CR0 ;;
{{ num('LR2', 2 * chunks) }}
{{ num('LR8', (rows + 2) * chunks) }}
{{ num('LR12', rows // 2) }}
packed_pair:
    SET LR6 CR0 ; SET LR5 CR0 ;;
    DEC LR6 1 ; INC LR5 2 ;;
packed_pair_row:
    LD.MULT R0 LR2 {{ cr.staged }} ;;
    LD.MULT R1 LR8 {{ cr.staged }} ;;
    SET LR1 CR0 ; SET LR4 CR0 ;;
    DEC LR1 1 ; INC LR4 127 ;;
{{ num('LR9', 64) }}
packed_pair_lane:
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; AGG.SUM.FIRST LR6 {{ one }} ; INC LR6 1 ; INC LR1 1 ;;
    MULT.EE LR4 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM LR6 {{ one }} ; INC LR4 1 ; DEC LR9 1 ; BNE LR9 CR1 packed_pair_lane ;;
    INC LR2 1 ; INC LR8 1 ; DEC LR5 1 ; BNE LR5 CR1 packed_pair_row ;;
    LD.MULT R0 LR10 {{ cr.tmp }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR12 1 ; BNE LR12 CR1 packed_pair ;;
    HALT ;;
{% else %}
    SET LR7 CR0 ; SET LR10 CR0 ;;
    DEC LR7 1 ; INC LR10 7 ; SET LR0 CR0 ;;
    SET LR1 CR0 ;;
    INC LR1 128 ;;
{{ num('LR2', 2 * chunks) }}
{{ num('LR8', (rows + 2) * chunks) }}
{{ num('LR12', rows) }}
direct_row:
{{ num('LR14', chunks + 1) }}
direct_chunk:
    LD.MULT R0 LR2 {{ cr.staged }} ;;
    LD.MULT R1 LR8 {{ cr.staged }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD.FIRST ;;
    MULT.VE LR1 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.ADD ; LD.MULT R0 LR10 {{ cr.tmp }} ; DEC LR14 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR2 1 ; INC LR8 1 ; BNE LR14 CR1 direct_chunk ;;
    DEC LR12 1 ; BNE LR12 CR1 direct_row ;;
    HALT ;;
{% endif %}
{% if false %}
    SET LR7 CR0 ; SET LR6 CR0 ; SET LR10 CR0 ;;
    DEC LR7 1 ; SET LR1 CR0 ;;
    INC LR10 7 ; INC LR1 128 ;;
{{ num('LR14', out0_d1) }}
output_channel:
    SET LR2 LR6 ;;
{{ num('LR13', out0_d0) }}
output_batch:
{{ num('LR12', out0_d2 * chunks) }}
{{ num('LR8', rows * chunks) }}
    ADD LR8 LR8 LR2 ;;
output_row:
    LD.MULT R0 LR2 {{ cr.staged }} ;;
    LD.MULT R1 LR8 {{ cr.staged }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD.FIRST ;;
    MULT.VE LR1 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.ADD ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR2 1 ; INC LR8 1 ;;
    DEC LR12 1 ; BNE LR12 CR1 output_row ;;
{{ num('LR9', (out0_d1 - 1) * out0_d2 * chunks) }}
    ADD LR2 LR2 LR9 ; DEC LR13 1 ; BNE LR13 CR1 output_batch ;;
{{ num('LR9', out0_d2 * chunks) }}
    ADD LR6 LR6 LR9 ; DEC LR14 1 ; BNE LR14 CR1 output_channel ;;
    HALT ;;
{% if false %}
    SET LR2 CR0 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
    SET LR1 CR0 ;;
    INC LR1 128 ;;
{{ num('LR8', rows * chunks) }}
{{ num('LR9', rows * chunks - 2) }}
{{ num('LR10', 7) }}
{% if n >= 128 and n % 128 == 0 and out0_d2 == 1 %}
{{ num('LR9', rows * chunks) }}
{{ num('LR12', chunks) }}
{{ num('LR14', 15 * chunks) }}
{% endif %}
{% if n >= 128 and n % 128 == 0 %}
direct_output:
    LD.MULT R0 LR2 {{ cr.staged }} ;;
    LD.MULT R1 LR8 {{ cr.staged }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD.FIRST ;;
    MULT.VE LR1 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.ADD ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
{% if n >= 128 and n % 128 == 0 and out0_d2 == 1 %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR2 1 ; INC LR8 1 ;;
    DEC LR12 1 ;;
    BNE LR12 CR0 direct_next ;;
{{ num('LR12', 15 * chunks) }}
direct_zero:
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity CR0.L {{ qo }} {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR12 1 ; BNE LR12 CR1 direct_zero ;;
{{ num('LR12', chunks) }}
direct_next:
    BLT.S LR2 LR9 direct_output ;;
    HALT ;;
{% else %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.scratch_qf }}.H {{ cr.staged }} LR7 ; INC LR7 1 ; INC LR2 1 ; INC LR8 1 ; BLT.S LR7 LR9 direct_output ;;
{% endif %}
{% if false %}
{{ num('LR9', (((out0_d2 + 15)//16)*16-out0_d2)*chunks) }}
packed_zero_direct:
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity CR0.L {{ qo }} {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR9 1 ; BNE LR9 CR1 packed_zero_direct ;;
    HALT ;;
{% endif %}
{% endif %}
{% endif %}
{% endif %}
    SET LR2 CR0 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
{{ num('LR14', out0_d0 * out0_d1) }}
packed_plane:
{% if n >= 128 and n % 128 == 0 %}
{{ num('LR12', out0_d2 * chunks) }}
packed_copy:
    LD.MULT R0 LR2 {{ cr.staged }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD.FIRST ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR2 1 ; DEC LR12 1 ; BNE LR12 CR1 packed_copy ;;
{{ num('LR9', (((out0_d2 + 15)//16)*16-out0_d2)*chunks) }}
{% if (((out0_d2 + 15)//16)*16-out0_d2)*chunks %}
packed_zero:
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity CR0.L {{ qo }} {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR9 1 ; BNE LR9 CR1 packed_zero ;;
{% endif %}
{% else %}
{{ num('LR12', (out0_d2 + 15)//16) }}
packed_group:
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
{% for slot in range(16) %}
{% if slot > 0 and out0_d2 % 16 and slot == out0_d2 % 16 %}    BEQ LR12 CR1 packed_tail ;;{% endif %}
    LD.MULT R0 LR2 {{ cr.staged }} ; SET LR1 CR0 ;;
{{ num('LR11', rows * chunks) }}
    ADD LR11 LR11 LR2 ; LD.MULT R1 LR11 {{ cr.staged }} ;;
    DEC LR1 1 ;;
    SET LR4 LR1 ;;
    INC LR4 128 ;;
{{ num('LR9', n) }}
packed_lane_{{slot}}:
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; AGG.SUM.FIRST LR8 {{ one }} ; INC LR8 1 ; INC LR1 1 ;;
    MULT.EE LR4 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM LR8 {{ one }} ; INC LR4 1 ; DEC LR9 1 ; BNE LR9 CR1 packed_lane_{{slot}} ;;
    INC LR2 1 ;;
{% if (slot + 1) * n % 128 == 0 and not loop.last %}
    ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR7 ; INC LR7 1 ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
{% endif %}
{% endfor %}
{% if out0_d2 % 16 %}packed_tail:{% endif %}
    ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR12 1 ; BNE LR12 CR1 packed_group ;;
{% endif %}
    DEC LR14 1 ; BNE LR14 CR1 packed_plane ;;
    HALT ;;
{% if opack > 1 %}
{{ num('LR2', rows * chunks) }}
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
{{ num('LR14', out0_d0 * out0_d1) }}
pack_channel:
{{ num('LR12', (out0_d2 + opack - 1) // opack) }}
pack_group:
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
{% for slot in range(opack) %}
{% if slot == 1 and out0_d2 % opack %}
    BEQ LR12 CR1 pack_tail ;;
{% endif %}
    SET LR1 CR0 ; LD.MULT R0 LR2 {{ cr.staged }} ;;
    DEC LR1 1 ;;
{{ num('LR9', n - 1) }}
pack_lane_{{slot}}:
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ qo }} ; AGG.SUM.FIRST LR8 {{ one }} ; INC LR8 1 ; INC LR1 1 ; DEC LR9 1 ; BNE LR9 CR0 pack_lane_{{slot}} ;;
    INC LR2 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity CR0.L {{ qo }} {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR12 1 ; BNE LR12 CR1 pack_group ;;
{% if out0_d2 % opack %}
    B pack_channel_end ;;
pack_tail:
    ACTIVATE.QUANTIZE identity {{ tail }} {{ qo }} {{ cr.out0 }} LR7 ; INC LR7 1 ;;
pack_channel_end:
{% endif %}
    DEC LR14 1 ; BNE LR14 CR1 pack_channel ;;
{% endif %}
{% if false %}
{% macro transpose_group(count, mask, label) %}
    SET LR8 CR0 ; SET LR5 LR1 ; LD.MULT R0 LR13 {{ cr.staged }} ;;
    DEC LR8 1 ; INC LR5 128 ;;
{{ num('LR9', count) }}
transpose_height_{{label}}:
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; AGG.SUM.FIRST LR8 {{ one }} ; ADD LR13 LR13 LR15 ; INC LR8 1 ; LD.MULT R1 LR13 {{ cr.staged }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM LR8 {{ one }} ; ADD LR13 LR13 LR11 ; DEC LR9 1 ; BNE LR9 CR1 transpose_height_{{label}} ; LD.MULT R0 LR13 {{ cr.staged }} ;;
    SET LR9 CR0 ;;
    INC LR9 7 ;;
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act }} {{ mask }} {{ qo }} {{ cr.out0 }} LR7 ; INC LR7 1 ;;
{% endmacro %}
{% macro transpose_x(label, count) %}
    SET LR1 CR0 ;;
{{ num('LR12', count) }}
transpose_x_{{label}}:
    ADD LR13 LR2 LR4 ;;
{{ num('LR14', out0_d1) }}
transpose_channel_{{label}}:
{% if out0_d2 // 128 %}
{{ num('LR10', out0_d2 // 128) }}
transpose_groups_{{label}}:
{{ transpose_group(128, full, label ~ '_full') }}
    DEC LR10 1 ; BNE LR10 CR1 transpose_groups_{{label}} ;;
{% endif %}
{% if out0_d2 % 128 %}
{{ transpose_group(out0_d2 % 128, 'CR0.L', label ~ '_tail') }}
{% endif %}
    DEC LR14 1 ; BNE LR14 CR1 transpose_channel_{{label}} ;;
    INC LR1 1 ; DEC LR12 1 ; BNE LR12 CR1 transpose_x_{{label}} ;;
{% endmacro %}
    SET LR7 CR0 ; SET LR2 CR0 ;;
    DEC LR7 1 ;;
{{ num('LR6', out0_d0) }}
{{ num('LR11', chunks) }}
{{ num('LR15', rows * chunks) }}
    SUB LR11 LR11 LR15 ;;
transpose_batch:
    SET LR4 CR0 ;;
{% if chunks > 1 %}
{{ num('LR3', chunks-1) }}
transpose_chunks:
{{ transpose_x('full', 128) }}
    INC LR4 1 ; DEC LR3 1 ; BNE LR3 CR1 transpose_chunks ;;
{% endif %}
{{ transpose_x('tail', n - (chunks-1)*128) }}
{{ num('LR9', out0_d1 * out0_d2 * chunks) }}
    ADD LR2 LR2 LR9 ; DEC LR6 1 ; BNE LR6 CR1 transpose_batch ;;
    HALT ;;
{% endif %}
{# Transpose the completed logical rows into channel-lane output. #}
{% if false %}
{% if outer %}
    SET LR2 CR0 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
{{ num('LR9', rows-1) }}
outer_store:
    LD.MULT R0 LR2 {{ cr.staged }} ; INC LR7 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ tail }} {{ qo }} {{ cr.out0 }} LR7 ; INC LR2 1 ; BLT.S LR7 LR9 outer_store ;;
    HALT ;;
{% else %}
{% macro out_group(count, tag, ds) %}
    SET LR8 CR0 ; LD.MULT R0 LR13 {{ cr.staged }} ;;
    DEC LR8 1 ;;
{% if count <= 32 %}
{% for i in range(count) %}
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; AGG.SUM.FIRST LR8 {{ one }}{% if not loop.last %} ; LD.MULT R0 LR13 {{ cr.staged }} ; ADD LR13 LR13 LR11{% endif %} ; INC LR8 1 ;;
{% endfor %}
{% else %}
{{ num('LR9', count-1) }}
out_channels_{{tag}}:
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ cr.scratch_qf }}.H ; AGG.SUM.FIRST LR8 {{ one }} ; LD.MULT R0 LR13 {{ cr.staged }} ; ADD LR13 LR13 LR11 ; INC LR8 1 ; DEC LR9 1 ; BNE LR9 CR0 out_channels_{{tag}} ;;
{% endif %}
    SET LR9 CR0 ;;
    INC LR9 7 ;;
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.tiny }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR7 ; INC LR7 1 ;;
{% endmacro %}
    SET LR2 CR0 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
{{ num('LR11', out0_d2 * chunks) }}
{{ num('LR6', out0_d0) }}
out_batch:
{{ num('LR12', out0_d2) }}
out_height:
{% for c in range(chunks) %}
    SET LR1 CR0 ;;
{{ num('LR10', [128, n-c*128] | min - 1) }}
out_x_{{c}}:
    SET LR13 LR2 ;;
{% if out0_d1 // 128 %}
{{ num('LR14', out0_d1 // 128) }}
out_groups_{{c}}:
{{ out_group(128, 'full_' ~ c, full) }}
    DEC LR14 1 ; BNE LR14 CR1 out_groups_{{c}} ;;
{% endif %}
{% if out0_d1 % 128 %}
{{ out_group(out0_d1 % 128, 'tail_' ~ c, 'CR0.L') }}
{% endif %}
    INC LR1 1 ; DEC LR10 1 ; BNE LR10 CR0 out_x_{{c}} ;;
    INC LR2 1 ;;
{% endfor %}
    DEC LR12 1 ; BNE LR12 CR1 out_height ;;
{{ num('LR9', (out0_d1-1)*out0_d2*chunks) }}
    ADD LR2 LR2 LR9 ; DEC LR6 1 ; BNE LR6 CR1 out_batch ;;
    HALT ;;
{% endif %}
{% endif %}
