{# Read lane-3 rows directly; split normalized values retain residual precision. #}
{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% set packed = false %}
{% set outer = n == in0_d1 and n != in0_d3 %}
{% set candidate = 128 // in0_d3 if in0_d3 <= 128 else 1 %}
{% set ipack = 1 %}
{% macro num(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for shift in [28,21,14,7,0] %}
{% if value >= 2 ** (shift + 7) %}{% for bit in range(7) %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endfor %}{% endif %}
{% if (value // (2 ** shift)) % 128 %}    INC {{ reg }} {{ (value // (2 ** shift)) % 128 }} ;;{% endif %}
{% endfor %}
{% endmacro %}
{% if in0_d2 == 1 and not outer %}
{# Gather the producer's scalar-per-row layout into reduction rows. #}
    SET LR2 LR15 ; SET LR3 {{ cr.M }} ; SET LR0 CR0 ;;
    DEC LR3 1 ; DEC LR2 1 ;;
{{ num('LR9', in0_d0 * in0_d1) }}
gather_lane2_row:
{{ num('LR8', (in0_d3 + 127) // 128) }}
gather_lane2_chunk:
    SET LR5 CR0 ; LD.MULT R0 LR2 CR0 ; INC LR2 1 ;;
    DEC LR5 1 ;;
    SET LR6 CR0 ;;
    INC LR6 125 ;;
{% if in0_d3 % 128 >= 3 %}
    BNE LR8 CR1 gather_lane2_full_count ;;
    SET LR6 CR0 ; INC LR6 {{ (in0_d3 % 128) - 3 }} ;;
gather_lane2_full_count:
{% endif %}
gather_lane2_element:
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR5 {{ cr.full }}.H ; INC LR5 1 ; LD.MULT R0 LR2 CR0 ; INC LR2 1 ; BLT.S LR5 LR6 gather_lane2_element ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR5 {{ cr.full }}.H ; INC LR5 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.staged }} LR3 ; INC LR3 1 ;;
    DEC LR8 1 ; BNE LR8 CR1 gather_lane2_chunk ;;
    DEC LR9 1 ; BNE LR9 CR1 gather_lane2_row ;;
    SET LR15 {{ cr.staged }} ;;
    ADD LR15 LR15 {{ cr.M }} ;;
{% endif %}
{# The producer already supplies row-major input; no conversion is executed. #}
{% macro gather_group() %}
{% set per = [64, 128 // in0_d0] | min %}
{% for part in range((64 + per - 1) // per) %}
    LD.MULT R0 LR2 CR0 ; SET LR4 LR11 ; SET LR5 LR12 ;;
    INC LR2 1 ; ADDB LRD4 LR14 ;;
{% for k in range((per + 7) // 8) %}
    MULT.VE LR13 CR1 0 LR13 {{ full }} {{ q }} ; ACC.RESHAPE LRD4 LRD6 0 ;;
    ADDBI LRD4 {{ 8 * in0_d0 }} ; ADDBI LRD6 8 ;;
{% endfor %}
{% endfor %}
{% endmacro %}
{% macro gather_chunk(groups, ds) %}
    SET LR6 LR0 ; SET LR7 LR1 ;;
{% for g in range(groups) %}{{ gather_group() }}{% endfor %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.staged }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}
{% if true %}
{# Outer reduction reads packed rows directly. #}
{% elif in0_d3 >= 128 and in0_d3 % 128 == 0 and in0_d2 % 4 == 0 %}
{# Packed groups already coincide with contiguous full-width rows. #}
{% elif in0_d3 >= 128 and in0_d3 % 128 == 0 %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR0 CR0 ;;
{{ num('LR9', in0_d0 * in0_d1) }}
copy_input_plane:
{{ num('LR8', in0_d2 * ((in0_d3 + 127) // 128)) }}
copy_input_rows:
    ADD LR4 LR15 LR2 ; LD.MULT R0 LR4 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.staged }} LR3 ;;
    INC LR2 1 ; INC LR3 1 ; DEC LR8 1 ; BNE LR8 CR1 copy_input_rows ;;
{% set skip = ((in0_d2 + 3) // 4) * ((4 * in0_d3 + 127) // 128) - in0_d2 * ((in0_d3 + 127) // 128) %}
{% if skip > 0 %}{{ num('LR4', skip) }}    ADD LR2 LR2 LR4 ;;{% endif %}
    DEC LR9 1 ; BNE LR9 CR1 copy_input_plane ;;
{% elif in0_d3 <= 128 and 128 % in0_d3 == 0 and in0_d2 % 4 == 0 %}
{% set p = [4, 128 // in0_d3] | min %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR0 CR0 ;;
{{ num('LR9', in0_d0 * in0_d1 * in0_d2 // p) }}
unpack_input_rows:
    ADD LR4 LR15 LR2 ;;
    LD.MULT.CYCLIC LR4 CR0 LR0 ;;
    SET LR1 CR0 ;;
{% for i in range(p) %}
    MULT.RC.VE LR1 CR1 0 LR0 {{ tail }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.staged }} LR3 ;;
    INC LR3 1{% if not loop.last %} ; INC LR1 {{ in0_d3 }}{% endif %} ;;
{% endfor %}
    INC LR2 1 ;;
    BLT.S LR2 LR9 unpack_input_rows ;;
{% elif false %}
    SET LR14 CR0 ; SET LR3 CR0 ;;
    SET LR13 CR0 ;;
{{ num('LR0', 0x03020100) }}
{{ num('LR1', 0x07060504) }}
{{ num('LR11', (in0_d0 * 0x03020100) % 4294967296) }}
{{ num('LR12', (in0_d0 * 0x07060504) % 4294967296) }}
{{ num('LR10', in0_d0) }}
gather_input_batch:
    SET LR2 LR15 ;;
{{ num('LR9', in0_d1 * in0_d2) }}
gather_input_row:
{% if in0_d3 // 128 %}
{{ num('LR8', in0_d3 // 128) }}
gather_input_chunk:
{{ gather_chunk(2, full) }}
    DEC LR8 1 ; BNE LR8 CR1 gather_input_chunk ;;
{% endif %}
{% if in0_d3 % 128 %}
{{ gather_chunk((in0_d3 % 128 + 63) // 64, tail) }}
{% endif %}
    DEC LR9 1 ; BNE LR9 CR1 gather_input_row ;;
    INC LR14 1 ; DEC LR10 1 ; BNE LR10 CR1 gather_input_batch ;;
{% endif %}
{% macro lut(table, extra='', open=false, primed=false) %}
{% if not primed %}    DEC LR0 1 ;;{% endif %}
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} {% if primed %}LR5 ; INC LR5 1{% else %}LR0 ; INC LR0 1{% endif %} ;;
{% endfor %}
{% if not open and not primed %}    SET LR0 CR0 {{ extra }} ;;{% endif %}
{% endmacro %}
{% macro clear() %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
{% endmacro %}
{% if n < 128 %}
{% if outer %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR3 11 ; SET LR6 CR0 ;;
{{ num('LR10', ((in0_d2 + ipack - 1) // ipack) * ((in0_d3 * ipack + 127) // 128)) }}
{{ num('LR11', in0_d0) }}
outer_batch:
    SET LR7 CR0 ;;
outer_group:
    SET LR1 CR0 ;;
outer_pixel:
    SET LR8 CR0 ; ADD LR13 LR15 LR2 ;;
    DEC LR8 1 ;;
    LD.MULT R0 LR13 CR0 ;;
{{ num('LR12', n - 1) }}
outer_gather:
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ cr.full }}.H ; INC LR8 1 ; LD.MULT R0 LR13 CR0 ; ADD LR13 LR13 LR10 ; BLT.S LR8 LR12 outer_gather ;;
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR8 {{ cr.full }}.H ; ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.exps }} LR3 ; INC LR3 1 ; INC LR1 1 ;;
{{ num('LR12', ipack * in0_d3) }}
    BLT.S LR1 LR12 outer_pixel ;;
    INC LR2 1 ; INC LR7 1 ;;
{{ num('LR12', (in0_d2 + ipack - 1) // ipack) }}
    BLT.S LR7 LR12 outer_group ;;
{{ num('LR12', (in0_d1 - 1) * ((in0_d2 + ipack - 1) // ipack)) }}
    ADD LR2 LR2 LR12 ; DEC LR11 1 ; BNE LR11 CR1 outer_batch ;;
{% elif false %}
{% macro unpack(count) %}
    LD.MULT.CYCLIC LR2 {{ cr.staged }} LR0 ; SET LR1 CR0 ;;
{% for i in range(count) %}
{% if not loop.first %}    INC LR1 {{ n }} ;;{% endif %}
    MULT.RC.VE LR1 CR1 0 LR0 {{ tail }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.exps }} LR3 ; INC LR3 1 {% if loop.last %}; INC LR2 1{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR3 11 ; SET LR6 CR0 ;;
{{ num('LR6', in0_d0*in0_d1) }}
unpack_channel:
{% if in0_d2//ipack %}
    SET LR7 CR0 ;;
{{ num('LR7', in0_d2//ipack) }}
unpack_loop:
{{ unpack(ipack) }}
    DEC LR7 1 ; BNE LR7 CR1 unpack_loop ;;
{% endif %}
{% if in0_d2%ipack %}{{ unpack(in0_d2%ipack) }}{% endif %}
    DEC LR6 1 ; BNE LR6 CR1 unpack_channel ;;
{% endif %}
{% endif %}

{# Build the dyadic coefficients from nearby powers of two. #}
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
{% if false %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% for bit in range(30, -1, -1) %}
    ADD LR1 LR1 LR1 ;;
{% if ((out0_d0 * out0_d1 * (((out0_d2 + 8) // 9) * ((9 * out0_d3 + 1023) // 1024) * 8 if n < 128 else out0_d2 * ((out0_d3 + 127) // 128))) // (2 ** bit)) % 2 %}
    INC LR1 1 ;;
{% endif %}
{% endfor %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ; DEC LR2 1 ; DEC LR1 2 ;;
zero_output:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.H {{ qo }} {{ cr.out0 }} LR2 ; INC LR2 1 ; BLT.S LR2 LR1 zero_output ;;
{% endif %}
    SET LR0 CR0 ; SET LR6 CR0 ; SET LR14 CR0 ;;
    INC LR6 5 ; INC LR14 6 ; SET LR2 CR0 ;;
{{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR7 CR1 ; SET LR5 CR0 ;;
{{ power(1,'LR7') }}
{{ power(4,'LR6') }}
{{ power(4,'LR5') }}
{{ power(4,'LR14') }}
{{ coefficient('LR7','LR6',7) }}
{{ coefficient('LR5','LR14',4) }}
{% if packed %}
    B packed_start ;;
{% else %}
    SET LR13 CR0 ; SET LR4 CR0 ; SET LR8 {{ cr.K }}.L ;;
{% if n < 128 %}    SET LR2 CR0 ;;{% if outer %} INC LR2 12 ;;{% endif %}{% endif %}
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR13 ; INC LR13 128 ; DEC LR8 1 ;;
    SUB LR7 LR8 CR1 ; SET LR10 LR13 ; SET LR11 LR13 ;;
    SUB LR5 LR7 CR1 ; INC LR10 128 ; INC LR11 128 ;;
{% if not outer %}
{# Keep the original max, exponential and reciprocal reductions. #}
{% set act = 'relu' if act_out0 | default('identity') == 'identity' else act_out0 %}
{% set chunks = (n + 127) // 128 %}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR10 ; SET LR2 LR15 ; SET LR4 CR0 ; SET LR1 CR1 ;;
    ADD LR6 LR15 {{ cr.M }} ;;
    SET LR14 CR1 ;;
    INC LR14 1 ;;
    INC LR11 128 ; DEC LR4 1 ;;
row_max:
    SET LR5 LR2 ; SUB LR3 LR0 CR1 ; LD.MULT R0 LR2 CR0 ;;
{% for i in range(chunks) %}
{% set ds = tail if loop.last else full %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }} {% if not loop.last %}; INC LR5 1 ; LD.MULT R0 LR5 CR0{% else %}; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R0 LR2 CR0{% endif %} ;;
{% endfor %}
{{ lut(cr.lut_exp2, '; LD.MULT R1 LR1 ' ~ cr.tmp) }}
{% for i in range(chunks) %}
{% set ds = tail if loop.last else full %}
    MULT.RC.VV LR10 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR10 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; INC LR3 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3 {% if not loop.last %}; LD.MULT R0 LR2 CR0{% endif %} ;;
{% endfor %}
{{ lut(cr.lut_reciprocal, '; SET LR3 CR0 ; LD.MULT.CYCLIC LR0 ' ~ cr.roots ~ ' LR11') }}
{% for i in range(chunks) %}
{% set ds = tail if loop.last else full %}
    MULT.RC.VS LR11 0 LR0 {{ ds }} {{ root }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }} {% if not loop.last %}; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR11{% else %}; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ root }} {{ cr.tmp }} LR0{% endif %} ;;
{% endfor %}
    LD.MULT R1 LR0 {{ cr.tmp }} ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.roots }} LR11 ;;
{% for i in range(chunks) %}
{% set ds = tail if loop.last else full %}
    MULT.RC.VE LR11 LR13 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ root }} {{ cr.tmp }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.tmp }} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.K }}.H {{ cr.staged }} LR4 {% if not loop.last %}; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR11{% elif not (out0_d1 == 1 and n == out0_d3 and n < 128) %}; BLT.S LR2 LR6 row_max{% endif %} ;;
{% if out0_d1 == 1 and n == out0_d3 and n < 128 %}
    LD.MULT R0 LR4 {{ cr.staged }} ; ADD LR5 LR4 {{ cr.M }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.K }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.staged }} LR5 ; BLT.S LR2 LR6 row_max ;;
{% endif %}
{% endfor %}
{# Transpose into [batch, spatial, token, channel-block]. #}
{% if out0_d1 == 1 and n == out0_d3 and n < 128 %}
{{ num('LR9', rows) }}
{{ num('LR15', 128) }}
    SET LR14 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    INC LR14 6 ; LD.MULT R1 LR14 {{ cr.tmp }} ;;
short_packed_output:
    LD.MULT R0 LR2 {{ cr.staged }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; ACC.ADD.FIRST ; ADD LR5 LR2 {{ cr.M }} ; LD.MULT R0 LR5 {{ cr.staged }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act }} {{ tail }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR2 1 ; DEC LR9 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ cr.K }}.H ; ACC.ADD.FIRST ; INC LR4 1 ;;
    ACTIVATE.QUANTIZE identity CR0.L {{ qo }} {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; BNE LR9 CR0 short_packed_output ;;
    HALT ;;
{% elif out0_d0 == 1 and out0_d2 == 1 and n == out0_d3 and n % 128 == 0 %}
{{ num('LR9', out0_d0 * out0_d1 * chunks) }}
{{ num('LR15', 128) }}
    SET LR14 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    INC LR14 6 ; LD.MULT R1 LR14 {{ cr.tmp }} ;;
    LD.MULT R0 LR2 {{ cr.staged }} ;;
packed_full_output:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; ACC.ADD.FIRST ;;
    MULT.EE LR15 {{ cr.exps }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR2 1 ; DEC LR9 1 ;;
    INC LR4 1 ; LD.MULT R0 LR2 {{ cr.staged }} ; BNE LR9 CR0 packed_full_output ;;
{% if false %}
{{ num('LR9', (4 - out0_d1 % 4) * chunks) }}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; ACC.SUB ;;
packed_padding:
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ cr.K }}.H ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity CR0.L {{ qo }} {{ cr.out0 }} LR4 ; DEC LR9 1 ;;
    INC LR4 1 ; BNE LR9 CR0 packed_padding ;;
{% endif %}
    HALT ;;
{% else %}
{{ num('LR9', out0_d0) }}
{{ num('LR10', out0_d2 * chunks) }}
{{ num('LR15', 128) }}
    SET LR14 CR0 ;;
    INC LR14 6 ; LD.MULT R1 LR14 {{ cr.tmp }} ;;
    SET LR2 CR0 ; SUB LR4 LR0 CR1 ;;
{% if 1 < out0_d1 <= 128 %}
{{ num('LR12', out0_d1 - 1) }}
{{ num('LR13', [0, out0_d1 - 3] | max) }}
{% if out0_d1 == 2 %}    DEC LR13 1 ;;{% endif %}
{% endif %}
channel_batch_output:
{{ num('LR11', out0_d2) }}
channel_spatial_output:
{{ num('LR8', chunks) }}
channel_chunk_output:
    SET LR7 CR0 ;;
{{ num('LR6', 127) }}
{% if 1 < out0_d1 <= 128 %}
    LD.MULT R0 LR2 {{ cr.staged }} ;;
{% endif %}
{% if n % 128 %}
    BNE LR8 CR1 channel_token_output ;;
{{ num('LR6', n % 128 - 1) }}
{% endif %}
channel_token_output:
{% if 1 < out0_d1 <= 128 %}
    SET LR5 LR2 ; SUB LR3 LR0 CR1 ; INC LR4 1 ;;
channel_lane:
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; AGG.SUM.FIRST LR3 {{ cr.full }}.H ; ADD LR5 LR5 LR10 ; LD.MULT R0 LR5 {{ cr.staged }} ; INC LR3 1 ; BLT.S LR3 LR13 channel_lane ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; AGG.SUM.FIRST LR12 {{ cr.full }}.H ; LD.MULT R0 LR2 {{ cr.staged }} ;;
    MULT.EE LR15 {{ cr.exps }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act }} {{ cr.scratch_qf }}.H {{ qo }} {{ cr.out0 }} LR4 ; INC LR7 1 ; BLT.S LR7 LR6 channel_token_output ;;
{% else %}
    SET LR5 LR2 ;;
{% macro emit_channels(count, tag) %}
{{ num('LR12', count - 1) }}
    SET LR3 CR0 ; INC LR4 1 ; LD.MULT R0 LR5 {{ cr.staged }} ;;
{% if count > 1 %}
    DEC LR3 1 ;;
{{ num('LR13', [0, count - 3] | max) }}
{% if count == 2 %}    DEC LR13 1 ;;{% endif %}
channel_lane_{{ tag }}:
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; AGG.SUM.FIRST LR3 {{ cr.full }}.H ; ADD LR5 LR5 LR10 ; LD.MULT R0 LR5 {{ cr.staged }} ; INC LR3 1 ; BLT.S LR3 LR13 channel_lane_{{ tag }} ;;
{% endif %}
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; AGG.SUM.FIRST LR12 {{ cr.full }}.H ; ADD LR5 LR5 LR10 ;;
    MULT.EE LR15 {{ cr.exps }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act }} {{ full if count == 128 else cr.scratch_qf ~ '.H' }} {{ qo }} {{ cr.out0 }} LR4 ;;
{% endmacro %}
    {% if out0_d1 >= 128 %}
    {{ num('LR14', out0_d1 // 128) }}
channel_block_output:
    {{ emit_channels(128, 'full') }}
    DEC LR14 1 ; BNE LR14 CR1 channel_block_output ;;
    {% endif %}
    {% if out0_d1 % 128 %}
    {{ emit_channels(out0_d1 % 128, 'tail') }}
    {% endif %}
    INC LR7 1 ; BLT.S LR7 LR6 channel_token_output ;;
{% endif %}
    INC LR2 1 ; DEC LR8 1 ; BNE LR8 CR1 channel_chunk_output ;;
    DEC LR11 1 ; BNE LR11 CR1 channel_spatial_output ;;
{{ num('LR5', (out0_d1 - 1) * out0_d2 * chunks) }}
    ADD LR2 LR2 LR5 ; DEC LR9 1 ; BNE LR9 CR1 channel_batch_output ;;
    HALT ;;
{% endif %}
{% else %}
{% if n < 128 %}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; INC LR11 128 ; B single_start ;;
{% else %}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; INC LR11 128 ; BNE LR7 CR0 dispatch_single ;;
    BEQ {{ cr.tail }}.L {{ cr.full }}.L pair_start ;;
    B batch_partial_start ;;
dispatch_single:
    BEQ LR8 CR0 single_start ;;
{% if n == 512 %}
    B four_batch ;;
{% else %}
    B generic_row ;;
{% endif %}
{% endif %}

{# Transpose the normalized, row-major scratch into channel lanes. #}
{% macro transpose_init() %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR2 64 ; DEC LR3 1 ;;
{% endmacro %}
{% macro trans_num(reg, value, extra='') %}
    SET {{ reg }} CR0 {{ extra }} ;;
{% for shift in [28,21,14,7,0] %}
{% if value >= 2 ** (shift + 7) %}{% for bit in range(7) %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endfor %}{% endif %}
{% if (value // (2 ** shift)) % 128 %}    INC {{ reg }} {{ (value // (2 ** shift)) % 128 }} ;;{% endif %}
{% endfor %}
{% endmacro %}
transpose_start:
{% if false %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR0 CR0 ;;
    INC LR2 64 ; DEC LR3 1 ;;
{{ num('LR9', rows) }}
direct_row:
{% for chunk in range((n + 127) // 128) %}
    LD.MULT R0 LR2 {{ cr.roots }} ; ADD LR15 LR2 {{ cr.M }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.ADD.FIRST ; LD.MULT R0 LR15 {{ cr.roots }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; ACC.ADD ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {% if loop.last %}{{ tail }}{% else %}{{ full }}{% endif %} {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR2 1 {% if loop.last %}; DEC LR9 1 ; BNE LR9 CR1 direct_row{% endif %} ;;
{% endfor %}
    HALT ;;
{% endif %}
{% if false %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
{{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ; INC LR7 124 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
output_tiny:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; BLT.S LR8 LR7 output_tiny ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ cr.tail }}.H {{ cr.tmp }} LR0 ;;
{{ transpose_init() }}
{# Four output columns share a consumer row, with d2 lanes per column. #}
{% if false %}
{{ num('LR9', out0_d0 * out0_d1) }}
small_packed_channel:
    SET LR7 CR0 ; SET LR8 CR0 ;;
{{ num('LR6', n // 4) }}
small_packed_group:
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
{% for i in range(4) %}
    SET LR13 LR2 ;;
{{ num('LR14', i * out0_d2) }}
    DEC LR14 1 ;;
{{ num('LR10', out0_d2) }}
small_packed_gather_{{ i }}:
    {# Prime the next high-precision row before the pipelined gather. #}
    LD.MULT R0 LR13 {{ cr.roots }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM.FIRST LR14 {{ cr.full }}.H ; INC LR14 1 ; ADD LR15 LR13 {{ cr.M }} ; LD.MULT R0 LR15 {{ cr.roots }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; AGG.SUM LR14 {{ cr.full }}.H ; INC LR13 1 ; DEC LR10 1 ; BNE LR10 CR1 small_packed_gather_{{ i }} ;;
    INC LR7 1 ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ cr.scratch_qf }}.H {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR8 1 ;;
    BLT.S LR8 LR6 small_packed_group ;;
{{ num('LR12', out0_d2) }}
    ADD LR2 LR2 LR12 ; DEC LR9 1 ; BNE LR9 CR1 small_packed_channel ;;
    HALT ;;
{% elif false %}
{{ num('LR9', out0_d0 * out0_d1) }}
packed_channel:
    SET LR7 CR0 ; SET LR8 CR0 ;;
{{ num('LR6', n // 4) }}
{{ num('LR12', 128) }}
packed_group:
    SET LR14 CR0 ;; DEC LR14 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ; ADD LR13 LR2 {{ cr.M }} ;;
    LD.MULT R0 LR2 {{ cr.roots }} ;;
{% for i in range(4) %}
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM.FIRST LR14 {{ cr.full }}.H ; INC LR14 1 ; LD.MULT R0 LR13 {{ cr.roots }} {% if not loop.first %}; INC LR7 1{% endif %} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; AGG.SUM LR14 {{ cr.full }}.H {% if not loop.last %}; LD.MULT R0 LR2 {{ cr.roots }}{% else %}; LD.MULT R0 LR0 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ cr.scratch_qf }}.H {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR8 1 ; INC LR7 1 ;;
    BLT.S LR7 LR12 packed_no_chunk ;;
    SET LR7 CR0 ; INC LR2 1 ;;
packed_no_chunk:
    BLT.S LR8 LR6 packed_group ;;
    DEC LR9 1 ; BNE LR9 CR1 packed_channel ;;
    HALT ;;
{% else %}
{{ num('LR9', out0_d0 * out0_d1) }}
output_batch:
    SET LR8 CR0 ; SET LR7 CR0 ;;
{{ num('LR6', out0_d3 - 1) }}
output_column:
    SET LR4 LR2 ;;
output_channel:
{% if out0_d2 == 1 %}
    {# A single output lane needs no per-row gather loop. #}
    LD.MULT R0 LR4 {{ cr.roots }} ; ADD LR15 LR4 {{ cr.M }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM.FIRST LR0 {{ cr.full }}.H ; LD.MULT R0 LR15 {{ cr.roots }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; AGG.SUM LR0 {{ cr.full }}.H ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ cr.full }}.H {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% else %}
    ADD LR13 LR4 CR0 ;;
{{ num('LR11', out0_d2) }}
output_chunk:
    SET LR14 CR0 ;; DEC LR14 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
{{ num('LR12', 127) }}
    LD.MULT R0 LR13 {{ cr.roots }} ;;
output_gather:
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM.FIRST LR14 {{ cr.full }}.H ; INC LR14 1 ; ADD LR15 LR13 {{ cr.M }} ; LD.MULT R0 LR15 {{ cr.roots }} ;;
{% if (n + 127) // 128 <= 127 %}
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; AGG.SUM LR14 {{ cr.full }}.H ; DEC LR11 1 ; INC LR13 {{ (n + 127) // 128 }} ; LD.MULT R0 LR13 {{ cr.roots }} ; BEQ LR11 CR1 output_last ;;
    BLT.S LR14 LR12 output_gather ;;
{% else %}
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; AGG.SUM LR14 {{ cr.full }}.H ; DEC LR11 1 ; BEQ LR11 CR1 output_last ;;
{{ num('LR12', (n + 127) // 128) }}
    ADD LR13 LR13 LR12 ;;
{{ num('LR12', 127) }}
    LD.MULT R0 LR13 {{ cr.roots }} ; BLT.S LR14 LR12 output_gather ;;
{% endif %}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ full }} {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ; B output_chunk ;;
output_last:
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ cr.scratch_qf }}.H {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endif %}
    INC LR7 1 ; INC LR8 1 ; BEQ LR8 LR6 output_batch_done ;;
{{ num('LR12', 128) }}
    BLT.S LR7 LR12 output_column ;;
    SET LR7 CR0 ; INC LR2 1 ; B output_column ;;
output_batch_done:
{{ num('LR12', out0_d2 * ((n + 127) // 128) - (n - 1) // 128) }}
    ADD LR2 LR2 LR12 ; DEC LR9 1 ; BNE LR9 CR1 output_batch ;;
    HALT ;;
{% endif %}
{% endif %}
{% if outer %}
{# Preserve high and residual scratch components when transposing to spatial rows. #}
outer_direct_entry:
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
{{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ; INC LR7 124 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
outer_direct_tiny:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; BLT.S LR8 LR7 outer_direct_tiny ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ cr.tail }}.H {{ cr.tmp }} LR0 ;;
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    DEC LR3 1 ;;
{{ num('LR9', out0_d0) }}
outer_direct_batch:
    SET LR7 CR0 ;;
{{ num('LR10', out0_d1) }}
outer_direct_channel:
    SET LR2 LR6 ;; INC LR2 64 ;;
{{ num('LR11', out0_d2) }}
outer_direct_row:
    SET LR8 CR0 ;; DEC LR8 1 ;;
{% if out0_d3 > 32 %}{{ num('LR12', out0_d3) }}{% endif %}
    ADD LR4 LR2 {{ cr.M }} ; LD.MULT R0 LR2 {{ cr.roots }} ;;
{% if out0_d3 <= 32 %}
{% for i in range(out0_d3) %}
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM.FIRST LR8 {{ cr.full }}.H ; INC LR8 1 ; LD.MULT R0 LR4 {{ cr.roots }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; AGG.SUM LR8 {{ cr.full }}.H ; INC LR2 1 ; INC LR4 1 ; LD.MULT R0 LR2 {{ cr.roots }} ;;
{% endfor %}
{% else %}
outer_direct_pixel:
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM.FIRST LR8 {{ cr.full }}.H ; INC LR8 1 ; LD.MULT R0 LR4 {{ cr.roots }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; AGG.SUM LR8 {{ cr.full }}.H ; INC LR2 1 ; INC LR4 1 ; DEC LR12 1 ; LD.MULT R0 LR2 {{ cr.roots }} ; BNE LR12 CR1 outer_direct_pixel ;;
{% endif %}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ cr.scratch_qf }}.H {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ; DEC LR11 1 ; BNE LR11 CR1 outer_direct_row ;;
    INC LR7 1 ; DEC LR10 1 ; BNE LR10 CR1 outer_direct_channel ;;
{{ num('LR4', out0_d2 * out0_d3) }}
    ADD LR6 LR6 LR4 ; DEC LR9 1 ; BNE LR9 CR1 outer_direct_batch ;;
    HALT ;;
{% endif %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
{{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ; INC LR7 124 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
channel_tiny:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; BLT.S LR8 LR7 channel_tiny ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ cr.tail }}.H {{ cr.tmp }} LR0 ;;
{{ transpose_init() }}
{{ num('LR9', out0_d0) }}
{{ num('LR11', out0_d2 * ((n + 127) // 128)) }}
{{ num('LR12', 127 if n % 128 == 0 else 128) }}
{{ num('LR6', n) }}
channel_batch:
{{ num('LR10', out0_d2) }}
channel_row:
    SET LR7 CR0 ; SET LR8 CR0 ;;
channel_pixel:
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ; SUB LR13 LR2 LR11 ; SET LR14 CR0 ;;
    ADD LR4 LR13 {{ cr.M }} ; ADD LR13 LR13 LR11 ; DEC LR14 1 ; LD.MULT R0 LR2 {{ cr.roots }} ;;
{% macro gather_channel(next) %}
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM.FIRST LR14 {{ cr.full }}.H ; INC LR14 1 ; ADD LR4 LR4 LR11 ; LD.MULT R0 LR4 {{ cr.roots }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; AGG.SUM LR14 {{ cr.full }}.H ; {{ next }} ;;
{% endmacro %}
{% if out0_d1 <= 32 %}
{% for channel in range(out0_d1 - 1) %}
{{ gather_channel('LD.MULT R0 LR13 ' ~ cr.roots ~ ' ; ADD LR13 LR13 LR11') }}
{% endfor %}
{% else %}
{{ num('LR5', out0_d1 - 1) }}
channel_gather:
{{ gather_channel('LD.MULT R0 LR13 ' ~ cr.roots ~ ' ; ADD LR13 LR13 LR11 ; DEC LR5 1 ; BNE LR5 CR1 channel_gather') }}
{% endif %}
{{ gather_channel('LD.MULT R0 LR0 ' ~ cr.tmp) }}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ cr.scratch_qf }}.H {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR7 1 ; INC LR8 1 {% if n % 128 == 0 %}; BLT.S LR7 LR12 channel_pixel{% endif %} ;;
{% if n % 128 == 0 %}
    BEQ LR8 LR6 channel_row_done ;;
    SET LR7 CR0 ; INC LR2 1 ; B channel_pixel ;;
{% elif n > 128 %}
    BEQ LR8 LR6 channel_row_done ;;
    BLT.S LR7 LR12 channel_pixel ;;
    SET LR7 CR0 ; INC LR2 1 ; B channel_pixel ;;
{% else %}
    BNE LR8 LR6 channel_pixel ;;
{% endif %}
channel_row_done:
    INC LR2 1 ; DEC LR10 1 ; BNE LR10 CR1 channel_row ;;
{{ num('LR4', out0_d2 * ((n + 127) // 128) * (out0_d1 - 1)) }}
    ADD LR2 LR2 LR4 ; DEC LR9 1 ; BNE LR9 CR1 channel_batch ;;
    HALT ;;
{% if false %}
{% if not outer %}
direct_output_begin:
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR2 64 ; SET LR6 CR0 ; SET LR8 {{ cr.M }} ;;
    DEC LR8 1 ;;
{{ num('LR7', (n + 127) // 128) }}
direct_output_row:
    LD.MULT R0 LR2 {{ cr.roots }} ; ADD LR4 LR2 {{ cr.M }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.roots }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; ACC.ADD ; BEQ LR6 LR7 direct_output_tail ;;
    ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ full }} {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR2 1 ; BLT.S LR3 LR8 direct_output_row ;;
    HALT ;;
direct_output_tail:
    ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ tail }} {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR2 1 ; SET LR6 CR0 ; BLT.S LR3 LR8 direct_output_row ;;
    HALT ;;
{% endif %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
{{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ; INC LR7 {% if 32 < n < 128 %}24{% else %}124{% endif %} ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
vector_tiny:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; BLT.S LR8 LR7 vector_tiny ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ cr.tail }}.H {{ cr.tmp }} LR0 ;;
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR2 64 ; DEC LR3 1 ;;
{{ num('LR9', out0_d0 * out0_d1) }}
transpose_plane_new:
    SET LR7 CR0 ; SET LR8 CR0 ;;
{{ num('LR6', out0_d3) }}
transpose_column_new:
    SET LR13 LR2 ;;
{{ num('LR11', out0_d2) }}
transpose_chunk_new:
    SET LR14 CR0 ;; DEC LR14 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
{% if n < 128 %}{{ num('LR12', 127) }}{% endif %}
transpose_gather_new:
    LD.MULT R0 LR13 {{ cr.roots }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM.FIRST LR14 {{ cr.full }}.H ; INC LR14 1 ; ADD LR15 LR13 {{ cr.M }} ; LD.MULT R0 LR15 {{ cr.roots }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; AGG.SUM LR14 {{ cr.full }}.H ; DEC LR11 1 {% if n < 128 %}; INC LR13 1{% endif %} ; BEQ LR11 CR1 transpose_last_new ;;
{% if n < 128 %}
{% else %}
{{ num('LR12', (n + 127) // 128) }}
    ADD LR13 LR13 LR12 ;;
{{ num('LR12', 127) }}
{% endif %}
    BLT.S LR14 LR12 transpose_gather_new ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ full }} {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ; B transpose_chunk_new ;;
transpose_last_new:
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ cr.scratch_qf }}.H {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR7 1 ; INC LR8 1 ;;
    BEQ LR8 LR6 transpose_plane_done_new ;;
{{ num('LR12', 128) }}
    BLT.S LR7 LR12 transpose_column_new ;;
    SET LR7 CR0 ; INC LR2 1 ; B transpose_column_new ;;
transpose_plane_done_new:
{{ num('LR12', out0_d2 * ((n + 127) // 128) - (n - 1) // 128) }}
    ADD LR2 LR2 LR12 ; DEC LR9 1 ; BNE LR9 CR1 transpose_plane_new ;;
    HALT ;;
{% if false %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
{{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ; INC LR7 124 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
transpose_new_tiny:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; BLT.S LR8 LR7 transpose_new_tiny ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ cr.tail }}.H {{ cr.tmp }} LR0 ;;
    SET LR15 CR0 ;; INC LR15 6 ;;
    LD.MULT R0 LR15 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.tail }}.H {{ cr.tmp }} LR15 ;;
    SET LR1 CR0 ;; INC LR1 128 ;;
    LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR1 ;;
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR2 64 ; DEC LR3 1 ;;
{% if out0_d2 == 1 and n >= 128 and n % 128 == 0 %}
{{ num('LR9', out0_d0 * out0_d1) }}
packed_out_channel:
    SET LR7 CR0 ; SET LR8 CR0 ;;
{{ num('LR6', n // 4) }}
packed_out_group:
    SET LR14 CR0 ;; DEC LR14 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
{% for i in range(4) %}
    LD.MULT R0 LR2 {{ cr.roots }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM.FIRST LR14 {{ cr.full }}.H ; INC LR14 1 ;;
    SET LR15 CR0 ;; INC LR15 140 ;; INC LR15 140 ;;
    BNE {{ q }} LR15 packed_out_no_bias_{{ i }} ;;
    MULT.RC.VE LR1 LR7 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM LR14 {{ cr.full }}.H ;;
packed_out_no_bias_{{ i }}:
    ADD LR13 LR2 {{ cr.M }} ; LD.MULT R0 LR13 {{ cr.roots }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; AGG.SUM LR14 {{ cr.full }}.H ;;
    INC LR7 1 ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ cr.scratch_qf }}.H {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR8 1 ;;
    SET LR12 CR0 ;; INC LR12 128 ;;
    BLT.S LR7 LR12 packed_out_no_chunk ;;
    SET LR7 CR0 ; INC LR2 1 ;;
packed_out_no_chunk:
    BLT.S LR8 LR6 packed_out_group ;;
    DEC LR9 1 ; BNE LR9 CR1 packed_out_channel ;;
    HALT ;;
{% elif n < 128 and out0_d2 <= 32 and n % 4 == 0 %}
{{ num('LR9', out0_d0 * out0_d1) }}
small_out_channel:
    SET LR7 CR0 ; SET LR8 CR0 ;;
{{ num('LR6', n // 4) }}
small_out_group:
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
{% for i in range(4) %}
    SET LR13 LR2 ;;
{{ num('LR14', i * out0_d2) }}
    DEC LR14 1 ;;
{{ num('LR10', out0_d2) }}
small_out_gather_{{ i }}:
    LD.MULT R0 LR13 {{ cr.roots }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM.FIRST LR14 {{ cr.full }}.H ; INC LR14 1 ;;
    ADD LR15 LR13 {{ cr.M }} ; LD.MULT R0 LR15 {{ cr.roots }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; AGG.SUM LR14 {{ cr.full }}.H ; INC LR13 1 ; DEC LR10 1 ; BNE LR10 CR1 small_out_gather_{{ i }} ;;
    INC LR7 1 ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ cr.scratch_qf }}.H {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR8 1 ;;
    BLT.S LR8 LR6 small_out_group ;;
{{ num('LR12', out0_d2) }}
    ADD LR2 LR2 LR12 ; DEC LR9 1 ; BNE LR9 CR1 small_out_channel ;;
    HALT ;;
{% else %}
{{ num('LR9', out0_d0) }}
transpose_new_batch:
    SET LR7 CR0 ; SET LR8 CR0 ;;
{{ num('LR6', out0_d3 - 1) }}
transpose_new_column:
    SET LR4 LR2 ;;
{{ num('LR10', out0_d1) }}
transpose_new_channel:
    SET LR13 LR4 ;;
{{ num('LR11', out0_d2) }}
transpose_new_chunk:
    SET LR14 CR0 ;; DEC LR14 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
transpose_new_gather:
    LD.MULT R0 LR13 {{ cr.roots }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM.FIRST LR14 {{ cr.full }}.H ; INC LR14 1 ;;
{% if n >= 128 %}
    SET LR15 CR0 ;; INC LR15 140 ;; INC LR15 140 ;;
    BNE {{ q }} LR15 transpose_new_no_bias ;;
    MULT.RC.VE LR1 LR7 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM LR14 {{ cr.full }}.H ;;
transpose_new_no_bias:
{% endif %}
    ADD LR13 LR13 {{ cr.M }} ; LD.MULT R0 LR13 {{ cr.roots }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.K }}.H ; AGG.SUM LR14 {{ cr.full }}.H ; SUB LR13 LR13 {{ cr.M }} ; DEC LR11 1 ; BEQ LR11 CR1 transpose_new_last ;;
{{ num('LR12', (n + 127) // 128) }}
    ADD LR13 LR13 LR12 ;;
{{ num('LR12', 127) }}
    BLT.S LR14 LR12 transpose_new_gather ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ full }} {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ; B transpose_new_chunk ;;
transpose_new_last:
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ cr.scratch_qf }}.H {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{{ num('LR12', out0_d2 * ((n + 127) // 128)) }}
    ADD LR4 LR4 LR12 ; DEC LR10 1 ; BNE LR10 CR1 transpose_new_channel ;;
    INC LR7 1 ; INC LR8 1 ; BEQ LR8 LR6 transpose_new_batch_done ;;
{{ num('LR12', 128) }}
    BLT.S LR7 LR12 transpose_new_column ;;
    SET LR7 CR0 ; INC LR2 1 ; B transpose_new_column ;;
transpose_new_batch_done:
{{ num('LR12', out0_d1 * out0_d2 * ((n + 127) // 128) - (n - 1) // 128) }}
    ADD LR2 LR2 LR12 ; DEC LR9 1 ; BNE LR9 CR1 transpose_new_batch ;;
    HALT ;;
{% endif %}
{% if false %}
{% if false %}
{% if out0_d2 == 1 %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
{{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ; INC LR7 124 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
one_tiny:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; BLT.S LR8 LR7 one_tiny ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ cr.tail }}.H {{ cr.tmp }} LR0 ;;
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR2 64 ; DEC LR3 1 ;;
{{ num('LR9', out0_d0) }}
one_batch:
    SET LR7 CR0 ; SET LR8 CR0 ;;
{{ num('LR6', n) }}
one_column:
    SET LR13 LR2 ;;
{{ num('LR12', out0_d1) }}
one_channel:
    LD.MULT R0 LR13 {{ cr.roots }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM.FIRST LR0 {{ cr.full }}.H ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ cr.full }}.H {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{{ num('LR4', (n + 127) // 128) }}
    ADD LR13 LR13 LR4 ; DEC LR12 1 ; BNE LR12 CR1 one_channel ;;
    INC LR7 1 ; INC LR8 1 ;;
    BEQ LR8 LR6 one_batch_done ;;
    SET LR4 CR0 ;;
    INC LR4 127 ;;
    INC LR4 1 ;;
    BLT.S LR7 LR4 one_column ;;
    SET LR7 CR0 ; INC LR2 1 ; B one_column ;;
one_batch_done:
{{ num('LR4', out0_d1 * ((n + 127) // 128) - (n - 1) // 128) }}
    ADD LR2 LR2 LR4 ; DEC LR9 1 ; BNE LR9 CR1 one_batch ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
{{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ; INC LR7 124 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
copy_tiny:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; BLT.S LR8 LR7 copy_tiny ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ cr.tail }}.H {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR2 {% if n < 128 %}12{% else %}64{% endif %} ; DEC LR3 1 ;;
{{ num('LR9', out0_d0) }}
copy_batch:
    SET LR7 CR0 ; SET LR8 CR0 ;;
{{ num('LR6', out0_d3) }}
copy_column:
    SET LR4 LR2 ;;
{{ num('LR10', out0_d1) }}
copy_channel:
    SET LR13 LR4 ;;
{{ num('LR11', out0_d2) }}
copy_chunk:
    SET LR14 CR0 ;;
    DEC LR14 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
copy_gather:
    LD.MULT R0 LR13 {% if n < 128 %}{{ cr.exps }}{% else %}{{ cr.roots }}{% endif %} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM.FIRST LR14 {{ cr.full }}.H ; INC LR14 1 ; DEC LR11 1 ;;
{{ num('LR12', (n + 127) // 128) }}
    ADD LR13 LR13 LR12 ; BEQ LR11 CR0 copy_last_chunk ;;
{{ num('LR12', 127) }}
    BLT.S LR14 LR12 copy_gather ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ full }} {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ; B copy_chunk ;;
copy_last_chunk:
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ cr.scratch_qf }}.H {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{{ num('LR12', out0_d2 * ((n + 127) // 128)) }}
    ADD LR4 LR4 LR12 ; DEC LR10 1 ; BNE LR10 CR1 copy_channel ;;
    INC LR7 1 ; INC LR8 1 ;;
    BEQ LR8 LR6 copy_batch_done ;;
{{ num('LR12', 128) }}
    BLT.S LR7 LR12 copy_column ;;
    SET LR7 CR0 ; INC LR2 1 ; B copy_column ;;
copy_batch_done:
{{ num('LR12', out0_d1 * out0_d2 * ((n + 127) // 128) - (n - 1) // 128) }}
    ADD LR2 LR2 LR12 ; DEC LR9 1 ; BNE LR9 CR1 copy_batch ;;
    HALT ;;
{% endif %}
{% else %}
{% if false %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR9 CR0 ;;
    DEC LR3 1 ; SET LR5 CR0 ;;
    INC LR5 127 ;;
{{ num('LR10', out0_d0) }}
outer_copy_batch:
    SET LR7 CR0 ;;
{{ num('LR11', out0_d1) }}
outer_copy_channel:
    SET LR2 LR9 ;;
    INC LR2 11 ;;
{{ num('LR6', out0_d2 * out0_d3) }}
outer_copy_chunk:
    {# The scratch rows use channel lanes; gather each channel into its
       consumer's contiguous spatial plane, including its final short row. #}
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
outer_copy_pixel:
    LD.MULT R0 LR2 {{ cr.exps }} ; INC LR2 1 ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM.FIRST LR8 {{ cr.full }}.H ; INC LR8 1 ; DEC LR6 1 ;;
    BEQ LR6 CR0 outer_copy_last ;;
    BLT.S LR8 LR5 outer_copy_pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ; B outer_copy_chunk ;;
outer_copy_last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.scratch_qf }}.H {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR7 1 ; DEC LR11 1 ; BNE LR11 CR1 outer_copy_channel ;;
{{ num('LR6', out0_d2 * out0_d3) }}
    ADD LR9 LR9 LR6 ; DEC LR10 1 ; BNE LR10 CR1 outer_copy_batch ;;
    HALT ;;
{% else %}
    {# Remove the minimum-scale residue left by quantizing an all-zero scratch row. #}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
{{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ; INC LR7 124 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
transpose_tiny:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; BLT.S LR8 LR7 transpose_tiny ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ cr.tail }}.H {{ cr.tmp }} LR0 ;;
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR2 {% if n < 128 %}12{% else %}64{% endif %} ; DEC LR3 1 ;;
{{ trans_num('LR9', out0_d0) }}
{{ trans_num('LR11', out0_d2 * ((n + 127) // 128)) }}
transpose_batch:
{{ trans_num('LR10', out0_d2) }}
transpose_row:
    SET LR7 CR0 ; SET LR8 CR0 ;;
{{ trans_num('LR6', n) }}
transpose_column:
{{ trans_num('LR12', out0_d1, '; SET LR13 LR2') }}
transpose_group:
    SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR15 127 ; DEC LR14 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
{% if out0_d1 <= 32 %}
    LD.MULT R0 LR13 {% if n < 128 %}{{ cr.exps }}{% else %}{{ cr.roots }}{% endif %} ;;
{% for channel in range(out0_d1) %}
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM.FIRST LR14 {{ cr.full }}.H ; INC LR14 1 {% if not loop.last %}; ADD LR13 LR13 LR11 ; LD.MULT R0 LR13 {% if n < 128 %}{{ cr.exps }}{% else %}{{ cr.roots }}{% endif %}{% endif %} ;;
{% endfor %}
    B transpose_partial ;;
{% else %}
transpose_channel:
    LD.MULT R0 LR13 {% if n < 128 %}{{ cr.exps }}{% else %}{{ cr.roots }}{% endif %} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; AGG.SUM.FIRST LR14 {{ cr.full }}.H ; ADD LR13 LR13 LR11 ; INC LR14 1 ; DEC LR12 1 ;;
    BEQ LR12 CR0 transpose_partial ;;
    BLT.S LR14 LR15 transpose_channel ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ full }} {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ; B transpose_group ;;
{% endif %}
transpose_partial:
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.tail }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ cr.scratch_qf }}.H {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR7 1 ; INC LR8 1 ;;
    BEQ LR8 LR6 transpose_row_done ;;
    INC LR15 1 ;;
    BLT.S LR7 LR15 transpose_column ;;
    SET LR7 CR0 ; INC LR2 1 ; B transpose_column ;;
transpose_row_done:
{% if n % 128 %}    INC LR2 1 ;;
{% else %}    INC LR2 1 ;;
{% endif %}
    DEC LR10 1 ; BNE LR10 CR1 transpose_row ;;
{{ trans_num('LR4', out0_d2 * ((n + 127) // 128) * (out0_d1 - 1)) }}
    ADD LR2 LR2 LR4 ; DEC LR9 1 ; BNE LR9 CR1 transpose_batch ;;
    HALT ;;
{% endif %}
{% endif %}
{% endif %}
{% endif %}
{% endif %}
{% endif %}
{% macro exp_store(ds, load='', first_load='', second_load='', with_lut=true, primed=false) %}
{% if with_lut %}{{ lut(cr.lut_exp2, primed=primed) }}{% endif %}
{# Two dyadic terms approximate log2(e)/2 with relative error below 5e-5. #}
{% for index in ['LR0','LR13'] %}
    MULT.RC.VV {{ index }} R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST {{ first_load }}{% endif %} ;;
    MULT.RC.VE {{ index }} LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3 {{ load }}{% else %} {{ second_load }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% set act = 'relu' if act_out0 | default('identity') == 'identity' else act_out0 %}
{% macro store(ds, slot, extra='', fmt=root, short=false) %}
{% if short %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ ds }} {{ fmt }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ cr.tail }}.H {{ cr.roots }} LR4 ; INC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.roots }} ; ADD LR15 LR4 {{ cr.M }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.tail }}.H ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.K }}.H {{ cr.roots }} LR15 {{ extra }} ;;
{% else %}
    INC LR4 64 ;;
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ ds }} {{ fmt }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ cr.tail }}.H {{ cr.roots }} LR4 ; INC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.roots }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.tail }}.H ; ACC.SUB ; ADD LR4 LR4 {{ cr.M }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.K }}.H {{ cr.roots }} LR4 ;;
    SUB LR4 LR4 {{ cr.M }} ;;
    DEC LR4 64 {{ extra }} ;;
{% endif %}
{% endmacro %}
{% macro sum_recip(ds, slot, first, extra='', offset='LR0', fmt=root, with_lut=true) %}
{% if with_lut %}{{ lut(cr.lut_reciprocal, open=true) }}{% endif %}
    MULT.RC.VS {{ slot }} 0 LR0 {{ ds }} {{ fmt }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ fmt }} {{ cr.tmp }} {{ offset }} {% if with_lut %}; SET LR0 CR0{% endif %} {{ extra }} ;;
{% endmacro %}

{% macro scale(ds, root_slot, exp_slot, extra='', fmt=root) %}
    MULT.RC.VE {{ root_slot }} LR13 0 LR0 {{ ds }} {{ fmt }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ fmt }} {{ cr.exps }} {{ exp_slot }} {{ extra }} ;;
{% endmacro %}
{% if outer %}
{% if packed %}
{# Reassemble just the current logical row. A segment never crosses a
   physical row boundary, so each reshape reads lanes in [0,127]. #}
{% set group_rows = (in0_d3 + 3) // 4 %}
packed_start:
    SET LR8 CR0 ; SET LR9 CR0 ; DEC LR2 1 ;;
packed_plane:
    SET LR11 CR0 ;;
{% for bit in range(0, 24, 7) %}
{% if bit %}
{% for i in range(7) %}    ADD LR11 LR11 LR11 ;;{% endfor %}
{% endif %}
    INC LR11 {{ (in0_d2 // (2 ** (21-bit))) % 128 }} ;;
{% endfor %}
packed_group:
    SET LR10 CR0 ;;
    INC LR10 32 ;;
packed_row:
    SET LR3 CR1 ; SET LR14 CR0 ;;
    INC LR3 1 ; INC LR14 128 ; B packed_chunk ;;
packed_tail:
    INC LR3 1 ; SET LR14 CR0 ;;
    INC LR14 {{ n - 128 }} ;;
packed_chunk:
    SET LR1 CR0 ;;
packed_segment:
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    SUB LR12 LR12 LR9 ; LD.MULT R0 LR8 {{ cr.staged }} ;;
    BGE.S LR14 LR12 packed_segment_size ;;
    SET LR12 LR14 ;;
packed_segment_size:
    SET LR4 {{ cr.K }}.L ; SET LR5 {{ cr.exps }} ; SUB LR14 LR14 LR12 ;;
    SET LR6 LR4 ; SET LR7 LR5 ; SET LR13 CR0 ;;
    ADDB LRD4 LR9 ; ADDB LRD6 LR1 ; INC LR13 8 ;;
    ADD LR9 LR9 LR12 ; ADD LR1 LR1 LR12 ;;
    BLT.S LR12 LR13 packed_segment_rest ;;
{% for i in range(16) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD4 LRD6 0 ; DEC LR12 8 ;;
    ADDBI LRD4 8 ; ADDBI LRD6 8 {% if not loop.last %}; BLT.S LR12 LR13 packed_segment_rest{% endif %} ;;
{% endfor %}
packed_segment_rest:
    BEQ LR12 CR0 packed_segment_done ; SUB LR15 LR13 LR12 ;;
    SUB LR12 LR0 LR15 ;;
    ADDB LRD4 LR12 ; ADDB LRD6 LR12 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD4 LRD6 LR15 ;;
packed_segment_done:
    SET LR13 CR0 ;;
    INC LR13 128 ;;
    BNE LR9 LR13 packed_segment_next ;;
    SET LR9 CR0 ; INC LR8 1 ;;
packed_segment_next:
    BNE LR14 CR0 packed_segment ; SET LR13 CR1 ;;
    INC LR13 1 ;;
    BNE LR3 LR13 packed_gather_done ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.roots }} LR3 ; B packed_tail ;;
packed_gather_done:
    ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.roots }} LR3 ;;
    SET LR6 CR0 ; SET LR14 CR0 ; SET LR13 CR0 ;;
    INC LR6 5 ; INC LR14 6 ; SET LR4 CR1 ;;
    INC LR13 128 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR13 ; INC LR4 1 ; SET LR1 CR1 ;;
    LD.MULT R0 LR4 {{ cr.roots }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR3 {{ cr.roots }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX LR0 {{ tail }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R0 LR4 {{ cr.roots }} ;;
{{ lut(cr.lut_exp2) }}
    LD.MULT R1 LR1 {{ cr.tmp }} ; SET LR5 LR3 ; SET LR3 CR0 ;;
{{ exp_store(full, '; LD.MULT R0 LR5 ' ~ cr.roots, with_lut=false) }}
    SET LR3 CR1 ;;
{{ exp_store(tail, with_lut=false) }}
    ADD LR12 LR13 LR13 ;;
    ADD LR15 LR12 LR13 ;;
    LD.MULT.CYCLIC LR0 {{ cr.roots }} LR12 ;;
    MULT.RC.VS LR12 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT.CYCLIC LR1 {{ cr.roots }} LR15 ;;
{{ sum_recip(tail, 'LR15', false) }}
    LD.MULT R1 LR0 {{ cr.tmp }} ; SET LR4 CR0 ;;
    INC LR4 4 ;;
    MULT.RC.VE LR12 LR13 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.roots }} LR4 ; ADD LR3 LR4 CR1 ;;
    MULT.RC.VE LR15 LR13 0 LR0 {{ tail }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ tail }} {{ root }} {{ cr.roots }} LR3 ; LD.MULT R0 LR4 {{ cr.roots }} ;;
{{ store(full, 'LR12', '; LD.MULT R0 LR3 ' ~ cr.roots) | replace('LR4', 'LR2') }}
{{ store(tail, 'LR15') | replace('LR4', 'LR2') }}
    BEQ LR2 {{ cr.M }} packed_done ;;
    BEQ LR11 CR1 packed_plane_end ; DEC LR11 1 ;;
    BNE LR10 CR1 packed_row ; DEC LR10 1 ;;
    INC LR8 {{ group_rows - (32 * n) // 128 }} ; SET LR9 CR0 ; B packed_group ;;
packed_plane_end:
    INC LR8 {{ group_rows - (((in0_d2 - 1) % 32 + 1) * n) // 128 }} ; SET LR9 CR0 ; B packed_plane ;;
packed_done:
    HALT ;;
{% else %}
{% if n >= 128 %}
{# Batch two-chunk rows so both lookup tables are amortized across rows. #}
batch_partial_start:
{% if n % 128 == 0 %}
    B generic_row ;;
{% else %}
    SET LR9 CR0 ; SET LR5 CR0 ; DEC LR4 1 ;;
    INC LR9 30 ; INC LR5 27 ;;
    BLT.S {{ cr.M }} LR9 batch_partial_fallback ;;
    SET LR9 {{ cr.M }} ;;
    DEC LR9 28 ;;
batch_partial_batch:
{{ lut(cr.lut_exp2, open=true) }}
    SET LR3 CR0 ; SET LR1 CR1 ; SET LR0 CR0 ;;
    LD.MULT R0 LR2 {{ cr.staged }} ; ADD LR12 LR2 CR1 ; DEC LR3 1 ;;
{% macro batch_partial_exp(next_row) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R1 LR12 {{ cr.staged }} ;;
    MULT.VE LR13 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX LR0 {{ tail }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 ; ADD LR2 LR2 {{ cr.K }}.L ;;
{% for ds in [full, tail] %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST {% if loop.first %}; LD.MULT R1 LR1 {{ cr.tmp }}{% endif %} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3 ; INC LR3 1 {% if loop.first %}; LD.MULT R0 LR12 {{ cr.staged }}{% elif next_row %}; LD.MULT R0 LR2 {{ cr.staged }} ; ADD LR12 LR2 CR1{% endif %} ;;
{% endfor %}
{% endmacro %}
{% for i in range(15) %}{{ batch_partial_exp(not loop.last) }}{% endfor %}
{{ lut(cr.lut_reciprocal) }}
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR10 ; INC LR3 1 ;;
{% macro batch_partial_norm(next_row) %}
{# The scaled roots must be quantized before the second multiplication. #}
    MULT.RC.VS LR10 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR11 ; INC LR3 1 ;;
    MULT.RC.VS LR11 0 LR0 {{ tail }} {{ root }} ; AGG.SUM LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR10 LR13 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.exps }} LR0 ;;
    MULT.RC.VE LR11 LR13 0 LR0 {{ tail }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ tail }} {{ root }} {{ cr.exps }} LR1 ; LD.MULT R0 LR0 {{ cr.exps }} ;;
    INC LR4 64 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ cr.tail }}.H {{ cr.roots }} LR4 ; INC LR4 1 ; LD.MULT R0 LR1 {{ cr.exps }} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ tail }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ tail }} {{ cr.tail }}.H {{ cr.roots }} LR4 ; INC LR4 1 {% if next_row %}; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR10 ; INC LR3 1{% endif %} ;;
    DEC LR4 64 ;;
{% endmacro %}
{% for i in range(14) %}{{ batch_partial_norm(true) }}{% endfor %}
{{ batch_partial_norm(false) }}
    BLT.S LR2 LR9 batch_partial_batch ;;
    BEQ LR2 {{ cr.M }} batch_partial_done ; SET LR2 {{ cr.M }} ; SET LR4 {{ cr.M }} ;;
    DEC LR2 30 ; DEC LR4 31 ; B batch_partial_batch ;;
batch_partial_fallback:
    B generic_row ;;
batch_partial_done:
    B transpose_start ;;
{% endif %}

{% if n == 512 %}
four_batch:
    SET LR14 LR2 ; SET LR3 CR0 ; SET LR1 CR1 ;;
    DEC LR3 1 ; SET LR9 {{ cr.M }} ;;
    SUB LR9 LR9 {{ cr.K }}.L ;;
{{ lut(cr.lut_exp2) }}
four_exp_row:
    SET LR4 LR2 ; LD.MULT R0 LR2 {{ cr.staged }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.staged }} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.staged }} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.staged }} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R0 LR2 {{ cr.staged }} ; SET LR4 LR2 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
{% for i in range(4) %}
{{ exp_store(full, '; INC LR3 1' ~ (' ; LD.MULT R0 LR4 ' ~ cr.staged ~ ' ; INC LR4 1' if not loop.last else ' ; ADD LR2 LR2 ' ~ cr.K ~ '.L ; BLT.S LR2 LR9 four_exp_row'), with_lut=false) }}
{% endfor %}
    SET LR2 LR14 ; SET LR3 CR0 ; SUB LR4 LR14 CR1 ;;
    DEC LR3 1 ;;
{{ lut(cr.lut_reciprocal) }}
four_sum_row:
    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; INC LR3 1 ;;
{% for i in range(4) %}
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ root }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }} {% if not loop.last %}; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; INC LR3 1{% else %}; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ root }} {{ cr.tmp }} LR0{% endif %} ;;
{% endfor %}
    LD.MULT R1 LR0 {{ cr.tmp }} ; SUB LR3 LR3 {{ cr.K }}.L ;;
{% for i in range(4) %}
    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.exps }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.exps }} ;;
{{ store(full, 'LR0', '; ADD LR2 LR2 ' ~ cr.K ~ '.L' if loop.last else '') }}
{% if loop.last %}    BLT.S LR2 {{ cr.M }} four_sum_row ;;
{% endif %}
{% endfor %}
    B transpose_start ;;
{% endif %}

generic_row:
{% set label = 'generic' %}
    SET LR4 LR2 ;;
{{ clear() }}
    ADD LR9 LR2 LR8 ; DEC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.staged }} ; INC LR4 1 ; DEC LR9 1 ; BEQ LR8 CR0 {{ label }}_max_single ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.staged }} ; INC LR4 1 ; BEQ LR4 LR9 {{ label }}_max_tail ;;
{{ label }}_max_next:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.staged }} ; INC LR4 1 ; BLT.S LR4 LR9 {{ label }}_max_next ;;
{{ label }}_max_tail:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX LR0 {{ tail }} ;;
    B {{ label }}_max_ready ;;
{{ label }}_max_single:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX.FIRST LR0 {{ tail }} ;;
{{ label }}_max_ready:
    SET LR1 CR1 ;;
    ACTIVATE.QUANTIZE relu {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
    SUB LR4 LR2 CR1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
    LD.MULT R0 LR4 {{ cr.staged }} ; INC LR4 1 ; SUB LR3 LR0 CR1 ;;
{# One exp2 table serves the full chunks and the tail. #}
{{ lut(cr.lut_exp2, '; BEQ LR8 CR0 ' ~ label ~ '_exp_tail') }}
{{ label }}_exp_loop:
{% if 1 < (n + 127) // 128 <= 32 %}
{% for i in range((n + 127) // 128 - 1) %}
{{ exp_store(full, '; LD.MULT R0 LR4 ' ~ cr.staged ~ ' ; INC LR4 1 ; INC LR3 1', with_lut=false) }}
{% endfor %}
{% else %}
{{ exp_store(full, '; LD.MULT R0 LR4 ' ~ cr.staged ~ ' ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 LR5 ' ~ label ~ '_exp_loop', with_lut=false) }}
{% endif %}
{{ label }}_exp_tail:
{{ exp_store(tail, '; INC LR3 1', with_lut=false) }}
{{ label }}_exp_ready:

{# Square the roots and take the reciprocal of their row sum. #}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.roots }} LR0 ; SET LR3 CR0 ; BEQ LR8 CR0 {{ label }}_sum_tail ;;
{{ label }}_sum_loop:
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; INC LR3 1 ; BLT.S LR3 LR7 {{ label }}_sum_loop ;;
{{ label }}_sum_tail:
{{ sum_recip(tail, 'LR0', false) }}
    LD.MULT R1 LR0 {{ cr.tmp }} ; SUB LR4 LR2 CR1 ; SET LR3 CR0 ;;

    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; BEQ LR8 CR0 {{ label }}_normalize_tail ;;
{{ label }}_normalize_loop:
{% macro normalize(ds, next_label='') %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ root }} {{ cr.exps }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.exps }}{% if not next_label %} ; ADD LR2 LR2 {{ cr.K }}.L{% endif %} ;;
{{ store(ds, 'LR0', '; LD.MULT.CYCLIC LR3 ' ~ cr.roots ~ ' LR0 ; INC LR3 1 ; BLT.S LR3 LR7 ' ~ next_label if next_label else '; BLT.S LR2 ' ~ cr.M ~ ' generic_row') }}
{% endmacro %}
{{ normalize(full, label ~ '_normalize_loop') }}
{{ label }}_normalize_tail:
{{ normalize(tail) }}
    B transpose_start ;;

pair_start:
    SET LR15 CR0 ; INC LR15 140 ;;
    INC LR15 140 ;;
    LD.MULT R0 LR2 {{ cr.staged }} ; ADD LR12 LR2 CR1 ; SET LR3 CR0 ; SET LR1 CR1 ; BEQ {{ q }} LR15 fast_init ;;
square_setup:
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR2 {{ cr.staged }} ;;
{% macro scale(ds, root_slot, exp_slot, extra='', fmt=root) %}
    MULT.RC.VE {{ root_slot }} LR13 0 LR0 {{ ds }} {{ fmt }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ fmt }} {{ cr.exps }} {{ exp_slot }} {{ extra }} ;;
{% endmacro %}
{% macro pair_max() %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR12 {{ cr.staged }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R0 LR2 {{ cr.staged }} ;;
{% endmacro %}
pair_square_row:
{{ pair_max() }}
{{ lut(cr.lut_exp2) }}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ root }} {{ cr.roots }} LR3 ; LD.MULT R0 LR12 {{ cr.staged }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.roots }} LR10 ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ root }} {{ cr.roots }} LR3 ;;
    MULT.RC.VS LR10 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT.CYCLIC LR1 {{ cr.roots }} LR11 ;;
{{ sum_recip(full, 'LR11', false, '; SUB LR4 LR2 CR1 ; ADD LR2 LR2 ' ~ cr.K ~ '.L') }}
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{{ scale(full, 'LR10', 'LR0') }}
{{ scale(full, 'LR11', 'LR1', '; LD.MULT R0 LR0 ' ~ cr.exps) }}
{{ store(full, 'LR10', '; LD.MULT R0 LR1 ' ~ cr.exps ~ ' ; BEQ LR2 ' ~ cr.M ~ ' pair_square_last') }}
{{ store(full, 'LR11', '; LD.MULT R0 LR2 ' ~ cr.staged ~ ' ; ADD LR12 LR2 CR1 ; SET LR3 CR0 ; B pair_square_row') }}
pair_square_last:
{{ store(full, 'LR11') }}
    B transpose_start ;;

fast_init:
    LD.MULT R0 LR6 {{ cr.tmp }} ; SET LR15 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR15 10 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
{% for i in range(2) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD {% if loop.last %}; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR15 ; B pair_cube_coeff{% endif %} ;;
{% endfor %}
pair_mixed_init:
    LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR7 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; SET LR8 CR0 ; INC LR7 125 ;;
tiny_loop:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; BLT.S LR8 LR7 tiny_loop ;;
{{ lut(cr.lut_exp2) }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ cr.tail }}.H {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR13 ;;
    SET LR9 {{ cr.M }} ; SET LR15 CR0 ;;
    LD.MULT R0 LR2 {{ cr.staged }} ; DEC LR9 2 ;;
{% macro mixed_max(extra='') %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR12 {{ cr.staged }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 {{ extra }} ;;
{% endmacro %}
    BEQ LR9 CR0 pair_mixed_prime ;;
    SET LR15 {{ cr.K }}.L ;;
pair_mixed_prime:
{{ mixed_max() }}
    LD.MULT R0 LR2 {{ cr.staged }} ;;
pair_direct_row:
{{ lut(cr.lut_exp2) }}
{% set direct_q = cr.tail ~ '.H' %}
{% for i in range(2) %}
    MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST {% if loop.first %}; LD.MULT R1 LR1 {{ cr.tmp }}{% else %}; INC LR3 1{% endif %} ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ direct_q }} {{ cr.roots }} LR3 {% if loop.first %}; LD.MULT R0 LR12 {{ cr.staged }}{% else %}; LD.MULT.CYCLIC LR0 {{ cr.roots }} LR10{% endif %} ;;
{% endfor %}
    MULT.RC.VE LR10 CR1 0 LR0 {{ full }} {{ direct_q }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT.CYCLIC LR1 {{ cr.roots }} LR11 ;;
{{ lut(cr.lut_reciprocal) }}
    MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ direct_q }} ; AGG.SUM LR0 {{ full }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ direct_q }} {{ cr.tmp }} LR0 ; SUB LR4 LR2 CR1 ; ADD LR2 LR2 {{ cr.K }}.L ; INC LR12 2 ; LD.MULT R0 LR15 {{ cr.staged }} ; BEQ LR2 LR9 fast_last ;;
{{ mixed_max('; LD.MULT R1 LR0 ' ~ cr.tmp) }}
{% macro fast_normalize(extra='') %}
    MULT.RC.VE LR10 LR13 0 LR0 {{ full }} {{ direct_q }} ; ACC.ADD.FIRST ;;
    INC LR4 64 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ direct_q }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ cr.tail }}.H {{ cr.roots }} LR4 ; INC LR4 1 ;;
    MULT.RC.VE LR11 LR13 0 LR0 {{ full }} {{ direct_q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ direct_q }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ cr.tail }}.H {{ cr.roots }} LR4 ; INC LR4 1 {{ extra }} ;;
    DEC LR4 64 ;;
{% endmacro %}
{{ fast_normalize('; LD.MULT R0 LR2 ' ~ cr.staged ~ ' ; SET LR3 CR0 ; INC LR15 2 ; BLT.S LR2 LR9 pair_direct_row') }}
    SET LR15 CR0 ; B pair_direct_row ;;
fast_last:
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{{ fast_normalize() }}
    B transpose_start ;;
unused_direct_row:
{# Cube the first chunk's roots, square the second's. Both reconstruct exp(x-max).
   Reduce the next row's maximum while loading this row's reciprocal. #}
{% set direct_q = root %}
{% for i in range(2) %}
    {% if loop.first %}MULT.RC.VV LR0 R0 0 LR0{% else %}MULT.VE LR0 CR1 0 LR0{% endif %} {{ full }} {{ q }} ; ACC.ADD.FIRST {% if loop.first %}; LD.MULT R1 LR1 {{ cr.tmp }}{% else %}; INC LR3 1{% endif %} ;;
    {% if loop.first %}MULT.RC.VE LR0 LR13 0 LR0{% else %}MULT.EE LR13 CR1 0 LR0{% endif %} {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ direct_q }} {{ cr.roots }} LR3 {% if loop.first %}; LD.MULT R0 LR12 {{ cr.staged }}{% else %}; LD.MULT.CYCLIC LR0 {{ cr.roots }} LR10{% endif %} ;;
{% endfor %}
    MULT.RC.VS LR10 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.exps }} LR0 ; LD.MULT.CYCLIC LR1 {{ cr.roots }} LR11 ;;
    MULT.RC.VS LR11 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT R0 LR0 {{ cr.exps }} ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ root }} {{ cr.tmp }} LR0 ; SUB LR4 LR2 CR1 ; ADD LR2 LR2 {{ cr.K }}.L ; INC LR12 2 ; LD.MULT R0 LR15 {{ cr.staged }} ; BEQ LR2 LR9 pair_direct_last ;;
{{ mixed_max('; LD.MULT R1 LR0 ' ~ cr.tmp) }}
{% macro direct_normalize(extra='') %}
    MULT.RC.VE LR10 LR13 0 LR0 {{ full }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ root }} {{ cr.roots }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.exps }} LR14 ;;
{{ scale(full, 'LR11', 'LR1', '; LD.MULT R0 LR0 ' ~ cr.roots, fmt=direct_q) }}
{{ store(full, 'LR14', '; LD.MULT R0 LR1 ' ~ cr.exps, direct_q) }}
{{ store(full, 'LR11', extra, direct_q) }}
{% endmacro %}
{{ direct_normalize('; LD.MULT R0 LR2 ' ~ cr.staged ~ ' ; SET LR3 CR0 ; INC LR15 2 ; BLT.S LR2 LR9 pair_direct_row') }}
    SET LR15 CR0 ; B pair_direct_row ;;
pair_direct_last:
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{{ direct_normalize() }}
    B transpose_start ;;

pair_cube_coeff:
{{ lut(cr.lut_exp2) }}
{# log2(e)/3, approximated by dyadic terms before rounding to the input QF. #}
    SET LR5 CR0 ; SET LR3 CR0 ; SET LR7 CR1 ;;
    INC LR5 2 ; INC LR3 3 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ power(1,'LR7') }}
{{ power(5,'LR6') }}
{{ power(2,'LR14') }}
{{ power(3,'LR5') }}
{{ power(3,'LR3') }}
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; LD.MULT R0 LR5 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR3 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    SET LR14 LR13 ; SET LR3 CR0 ; B pair_mixed_init ;;

{% endif %}
{% endif %}
{% if outer %}
single_start:
    SET LR1 CR1 ; SET LR9 {{ cr.M }} ;;
    INC LR4 63 ; DEC LR9 1 ; SET LR5 CR0 ; LD.MULT R0 LR2 {{ cr.exps if outer else cr.staged }} ; BEQ LR9 CR0 single_last ;;
{% macro single_max(extra='') %}
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE relu {{ cr.full }}.H {{ q }} {{ cr.tmp }} LR1 {{ extra }} ;;
{% endmacro %}
{% macro single_exp(extra='') %}
{{ single_max('; DEC LR5 1 ; SET LR3 CR0 ; INC LR2 1') }}
{# Load the maximum first so the exponent arithmetic can share LUT words. #}
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
{% for i in range(2) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
{% endfor %}
    MULT.RC.VV LR0 R0 0 LR0 {{ tail }} {{ q }} ; ACC.ADD.FIRST ; LD.LUT 2 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ tail }} {{ q }} ; ACC.SUB ; LD.LUT 3 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ tail }} {{ q }} ; ACC.ADD ; LD.LUT 4 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    MULT.RC.VE LR13 LR13 0 LR0 {{ tail }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ tail }} {{ root }} {{ cr.roots }} LR3 {{ extra }} ;;
{% endmacro %}
single_row:
{# Interleave two short rows so their root, reciprocal and scaled-root loads
   can issue alongside arithmetic for the other row. #}
{{ single_exp('; LD.MULT R0 LR2 ' ~ (cr.exps if outer else cr.staged)) }}
{{ single_max('; SET LR3 CR1') }}
{{ exp_store(tail, '', '; LD.MULT R1 LR1 ' ~ cr.tmp ~ ' ; INC LR2 1', '; LD.MULT.CYCLIC LR0 ' ~ cr.roots ~ ' LR10', with_lut=false) }}
{{ sum_recip(tail, 'LR10', true, '; LD.MULT.CYCLIC LR1 ' ~ cr.roots ~ ' LR11') }}
{{ sum_recip(tail, 'LR11', true, '; LD.MULT R1 LR0 ' ~ cr.tmp, 'LR1', with_lut=false) }}
{{ scale(tail, 'LR10', 'LR0', '; LD.MULT R1 LR1 ' ~ cr.tmp) }}
{{ scale(tail, 'LR11', 'LR1', '; LD.MULT R0 LR0 ' ~ cr.exps) }}
{{ store(tail, 'LR10', '; LD.MULT R0 LR1 ' ~ cr.exps, short=true) }}
{{ store(tail, 'LR11', '; SET LR5 CR0 ; LD.MULT R0 LR2 ' ~ (cr.exps if outer else cr.staged) ~ ' ; BLT.S LR2 LR9 single_row', short=true) }}
    BEQ LR2 {{ cr.M }} single_done ;;
single_last:
{{ single_exp() }}
    LD.MULT.CYCLIC LR0 {{ cr.roots }} LR10 ;;
{{ sum_recip(tail, 'LR10', true) }}
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{{ scale(tail, 'LR10', 'LR0') }}
    LD.MULT R0 LR0 {{ cr.exps }} ;;
{{ store(tail, 'LR10', short=true) }}
single_done:
    B transpose_start ;;
{% endif %}

{% if n < 128 and outer %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for bit in range(30, -1, -1) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% if (value // (2 ** bit)) % 2 %}    INC {{ reg }} 1 ;; {% endif %}
{% endfor %}
{% endmacro %}
{% macro pack_items(count) %}
{% for i in range(count) %}
    SET LR4 LR12 ; SET LR5 LR13 ; SET LR6 LR12 ;;
    SET LR7 LR13 ; LD.MULT.CYCLIC LR8 {{ cr.exps }} LR0 ;;
{% if i*n %}    ADDBI LRD6 {{ i*n }} ;; {% endif %}
{% if n // 8 %}
{% for j in range(n // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD4 LRD6 0{% if loop.first %} ; INC LR8 1{% else %} ; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
{% endfor %}
{% endif %}
{% if n % 8 %}
    ADDBI LRD4 {{ n % 8 if n // 8 else 256 - (8 - n % 8) }} ; ADDBI LRD6 {{ n % 8 if n // 8 else 256 - (8 - n % 8) }}{% if not n // 8 %} ; INC LR8 1{% endif %} ; MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD4 LRD6 {{ 8-n%8 }} ;;
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {% if count == 128 // n %}{{ full }}{% elif count == 1 %}{{ tail }}{% else %}{{ cr.scratch_qf }}.H{% endif %} {{ qo }} {{ cr.out0 }} LR9 ; INC LR9 1 ;;
{% endmacro %}
pack_start:
{{ number('LR12',50462976) }}
{{ number('LR13',117835012) }}
{{ number('LR11',out0_d0*out0_d1) }}
    SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR8 12 ;;
    DEC LR9 1 ;;
pack_channel:
{% if false %}
{% macro general_pack(count) %}
{% for block in range((count*n + 127)//128) %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
{% for r in range(count) %}
{% set lo = [r*n, block*128] | max %}
{% set hi = [(r+1)*n, (block+1)*128] | min %}
{% if hi > lo %}
    SET LR1 LR8 ;;
    INC LR1 {{ r }} ; LD.MULT.CYCLIC LR1 {{ cr.exps }} LR0 ;;
    SET LR4 LR12 ; SET LR5 LR13 ; SET LR6 LR12 ;;
    SET LR7 LR13 ;;
    ADDBI LRD4 {{ (lo-r*n) % 256 }} ; ADDBI LRD6 {{ (lo-block*128) % 256 }} ;;
{% set whole = (hi-lo)//8 %}
{% set rest = (hi-lo)%8 %}
{% if whole %}
    SET LR14 CR0 ;;
    INC LR14 {{ whole }} ;;
pack_{{ count }}_{{ block }}_{{ r }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD4 LRD6 0 ;;
    ADDBI LRD4 8 ; ADDBI LRD6 8 ; DEC LR14 1 ; BNE LR14 CR1 pack_{{ count }}_{{ block }}_{{ r }} ;;
{% endif %}
{% if rest %}
    ADDBI LRD4 {{ 256-(8-rest) }} ; ADDBI LRD6 {{ 256-(8-rest) }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD4 LRD6 {{ 8-rest }} ;;
{% endif %}
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qo }} {{ cr.out0 }} LR9 ; INC LR9 1 ;;
{% endfor %}
    INC LR8 {{ count }} ; INC LR9 {{ ((9*n+1023)//1024)*8 - (count*n+127)//128 }} ;;
{% endmacro %}
{% if out0_d2 // 9 %}
{{ number('LR10',out0_d2 // 9) }}
general_group:
{{ general_pack(9) }}
    DEC LR10 1 ; BNE LR10 CR1 general_group ;;
{% endif %}
{% if out0_d2 % 9 %}{{ general_pack(out0_d2 % 9) }}{% endif %}
{% else %}
{% set p = [2, 128 // n] | min %}
{% if out0_d2 // p %}
{% if out0_d2 // p <= 8 %}
{% for i in range(out0_d2 // p) %}{{ pack_items(p) }}{% endfor %}
{% else %}
{{ number('LR10',out0_d2 // p) }}
pack_group:
{{ pack_items(p) }}
    DEC LR10 1 ; BNE LR10 CR1 pack_group ;;
{% endif %}
{% endif %}
{% if out0_d2 % p %}{{ pack_items(out0_d2 % p) }}{% endif %}
{% endif %}
    DEC LR11 1 ; BNE LR11 CR1 pack_channel ;;
    HALT ;;
{% endif %}
{% endif %}
{% endif %}
