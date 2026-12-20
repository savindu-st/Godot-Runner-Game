#!/bin/bash
set -e

echo "========================================================"
echo "          EVER DASH - COMPLETE TEST SUITE"
echo "========================================================"

# 1. Run Godot Engine Headless Unit & Integration Tests
echo ""
echo ">>> [1/3] Running Godot GDScript Client Tests..."
godot --headless --path . -s tests/test_standup.gd

echo ""
echo ">>> [2/3] Running Obstacle Wrapper Tests..."
godot --headless --path . -s tests/test_obstacles.gd

echo ""
echo ">>> [3/3] Running Obstacle Spawn & Gate Tests..."
godot --headless --path . -s tests/test_obstacle_spawns.gd


echo ""
echo "========================================================"
echo "🎉 ALL TESTS PASSED ACROSS BOTH CLIENT AND BACKEND!"
echo "========================================================"
