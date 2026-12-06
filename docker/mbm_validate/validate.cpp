/* Replication helper (not upstream): validate a MotionBenchMaker dataset.
 * For every problem i: start and goal states must be within joint bounds and
 * collision-free in the stored geometric scene; the stored path must start at
 * the start state, end at the goal state, and be collision-free.
 * Usage: rosrun mbm_validate validate <dataset package:// or abs path> [start] [end]
 */
#include <motion_bench_maker/setup.h>
#include <robowflex_library/builder.h>
#include <robowflex_library/scene.h>
#include <robowflex_library/trajectory.h>
#include <robowflex_library/util.h>
#include <robowflex_ompl/ompl_interface.h>
#include <cstdio>

using namespace robowflex;

static bool stateValid(const ScenePtr &scene, const robot_state::RobotState &s, const std::string &group,
                       std::string &why)
{
    auto *jmg = s.getJointModelGroup(group);
    if (jmg && !s.satisfiesBounds(jmg, 1e-4))
    {
        why = "bounds";
        return false;
    }
    auto res = scene->checkCollision(s);
    if (res.collision)
    {
        why = "collision";
        return false;
    }
    return true;
}

static double groupDist(const robot_state::RobotState &a, const robot_state::RobotState &b, const std::string &group)
{
    auto *jmg = a.getJointModelGroup(group);
    return jmg ? a.distance(b, jmg) : a.distance(b);
}

int main(int argc, char **argv)
{
    ROS ros(argc, argv, "validate");
    if (argc < 2)
    {
        std::fprintf(stderr, "usage: validate <dataset> [start] [end]\n");
        return 2;
    }
    std::string dataset = argv[1];
    auto setup = std::make_shared<Setup>(dataset);
    int start = argc > 2 ? std::atoi(argv[2]) : 1;
    int end = argc > 3 ? std::atoi(argv[3]) : setup->getNumSamples();
    auto robot = setup->getRobot();
    const auto group = setup->getGroup();
    auto planner = setup->createPlanner("planner", OMPL::Settings());

    int ok_rbx = 0;
    int n = 0, ok_start = 0, ok_goal = 0, ok_path = 0, ok_all = 0, missing = 0;
    for (int i = start; i <= end; ++i)
    {
        auto scene = std::make_shared<Scene>(robot);
        auto request = std::make_shared<MotionRequestBuilder>(planner, group);
        if (!setup->loadGeometricScene(i, scene) || !setup->loadRequest(i, request))
        {
            ++missing;
            continue;
        }
        ++n;
        std::string why_s, why_g;
        auto s = request->getStartConfiguration();
        auto g = request->getGoalConfiguration();
        bool vs = stateValid(scene, *s, group, why_s);
        bool vg = stateValid(scene, *g, group, why_g);
        bool vp = false;
        double d0 = -1, d1 = -1;
        std::size_t wp = 0;
        auto traj = std::make_shared<Trajectory>(robot, group);
        if (setup->loadTrajectory(i, *s, traj))
        {
            wp = traj->getNumWaypoints();
            if (wp > 0)
            {
                const auto &rt = traj->getTrajectoryConst();
                d0 = groupDist(rt->getFirstWayPoint(), *s, group);
                d1 = groupDist(rt->getLastWayPoint(), *g, group);
                // Per-waypoint check: planning-group joint bounds + collision. (robowflex's
                // Trajectory::isCollisionFree also requires *all* robot joints, e.g. the Panda
                // finger joints, to satisfy bounds; reported separately as rbx_ok.)
                bool wp_ok = true;
                for (std::size_t k = 0; k < wp && wp_ok; ++k)
                {
                    std::string why;
                    wp_ok = stateValid(scene, rt->getWayPoint(k), group, why);
                    if (!wp_ok)
                        std::printf("[validate] %s #%d: waypoint %zu invalid (%s)\n", dataset.c_str(), i, k,
                                    why.c_str());
                }
                vp = wp_ok && d0 < 1e-3 && d1 < 1e-3;
                ok_rbx += traj->isCollisionFree(scene);
            }
        }
        ok_start += vs;
        ok_goal += vg;
        ok_path += vp;
        ok_all += (vs && vg && vp);
        if (!(vs && vg && vp))
            std::printf("[validate] %s #%d: start=%s goal=%s path=%s (wp=%zu d_start=%.4g d_goal=%.4g)\n",
                        dataset.c_str(), i, vs ? "ok" : why_s.c_str(), vg ? "ok" : why_g.c_str(),
                        vp ? "ok" : "BAD", wp, d0, d1);
    }
    std::printf("[validate] %s: problems=%d missing=%d start_valid=%d goal_valid=%d path_valid=%d all_valid=%d (robowflex isCollisionFree: %d)\n",
                dataset.c_str(), n, missing, ok_start, ok_goal, ok_path, ok_all, ok_rbx);
    std::fflush(stdout);
    return (n > 0 && ok_all == n) ? 0 : 1;
}
